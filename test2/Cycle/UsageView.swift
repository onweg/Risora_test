import SwiftUI
import PhotosUI

struct UsageView: View {
    @ObservedObject var model: CycleViewModel
    @State private var date = CycleCalendar.day(Date())
    @State private var adding = false
    @State private var pendingRemoval: UsageSource?
    @State private var photo: PhotosPickerItem?
    @State private var reading = false
    @State private var preview: ScreenImport?
    @State private var warning: String?
    var body: some View {
        let sources = model.state.usage?.sources ?? []
        List {
            NavigationLink("Статистика") { AttentionHistory(model: model) }
            NavigationLink("Как считать время") { ShortcutGuide() }
            SafariTrackingStatus(model: model)
            Section {
                DatePicker("День", selection: $date, in: ...Date(), displayedComponents: .date)
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(reading ? "Читаю снимок…" : "Добавить со скриншота", systemImage: "photo")
                }.disabled(reading)
                if let warning { Text(warning).font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("В настройках iPhone открой «Экранное время», выбери день и сделай снимок списка с длительностью. Здесь выбери ту же дату. Снимок обрабатывается на устройстве.")
            }
            Section {
                ForEach(sources.filter { !$0.archived }) { source in
                    NavigationLink {
                        UsageEditor(model: model, source: source, day: date)
                    } label: {
                        let row = model.state.usage?.record(source.id, on: date)
                        VStack(alignment: .leading) {
                            LabeledContent {
                                Text(row.map { UsageRank.label($0.seconds) } ?? "—")
                            } label: { Label(source.name, systemImage: source.website ? "globe" : "app") }
                            if row?.overrideSeconds != nil { Text("Внесён итог за день").font(.caption) }
                            if source.missedStop { Text("Таймер не остановился вовремя").font(.caption).foregroundStyle(.orange) }
                            if source.started != nil { Text("Идёт замер").font(.caption).foregroundStyle(.teal) }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Удалить", role: .destructive) { pendingRemoval = source }
                    }
                }
                Button("Добавить приложение или сайт", systemImage: "plus") { adding = true }
            } header: { Text("Мой список") } footer: {
                Text("Для приложений настрой «Команды». Для YouTube в Safari включи расширение. Чтобы исправить итог за день, нажми на название.")
            }
            if sources.contains(where: \.archived) {
                Section("Не отслеживаю") {
                    ForEach(sources.filter(\.archived)) { source in
                        NavigationLink(source.name) { UsageEditor(model: model, source: source, day: date) }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Удалить", role: .destructive) { pendingRemoval = source }
                            }
                    }
                }
            }
        }
        .navigationTitle("Экранное время").navigationBarTitleDisplayMode(.inline)
        .environment(\.timeZone, CycleCalendar.calendar.timeZone)
        .modifier(RemoveUsageSource(model: model, pending: $pendingRemoval))
        .sheet(isPresented: $adding) { NavigationStack { UsageEditor(model: model, source: nil, day: date) } }
        .sheet(item: $preview) { result in ImportConfirmation(model: model, result: result) }
        .onChange(of: photo) { _, selected in
            guard let selected else { return }
            let day = date
            warning = nil
            reading = true
            Task {
                defer { reading = false; photo = nil }
                do {
                    guard let data = try await selected.loadTransferable(type: Data.self) else { throw CycleError.invalidData }
                    let matched = try await Task.detached { try ScreenImport.parse(data, sources: sources) }.value
                    if matched.isEmpty {
                        warning = "Совпадений нет. Проверь названия в списке и видны ли часы и минуты на снимке."
                    } else { preview = ScreenImport(day: day, rows: matched) }
                } catch { warning = "Не удалось прочитать снимок. Время можно внести вручную." }
            }
        }
    }
}

private struct RemoveUsageSource: ViewModifier {
    @ObservedObject var model: CycleViewModel
    @Binding var pending: UsageSource?
    var onRemoved: () -> Void = {}

    func body(content: Content) -> some View {
        content.confirmationDialog("Удалить «\(pending?.name ?? "")» из списка?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible, presenting: pending) { item in
                Button("Удалить", role: .destructive) {
                    if model.change({ $0.usage?.removeSource(item.id) }) { onRemoved() }
                }
                Button("Отмена", role: .cancel) {}
            } message: { item in
                Text(item.started == nil ? "Прошлые записи останутся в отчётах." :
                     "Таймер остановится. Прошлые записи останутся в отчётах.")
            }
    }
}

private struct SafariTrackingStatus: View {
    @ObservedObject var model: CycleViewModel
    var body: some View {
        let sources = model.state.usage?.sources ?? []
        if let source = sources.first(where: { $0.website && !$0.archived && UsageLog.siteKey($0.name) == "youtube.com" }) {
            Section("YouTube в Safari") {
                if model.safariUnavailable {
                    Text("Не удалось получить данные Safari. Разблокируй iPhone и открой Risora ещё раз.").foregroundStyle(.orange)
                } else if let last = source.lastSafariEnd {
                    Label("Последний замер · \(CycleCalendar.label(last, format: "d MMM, HH:mm"))", systemImage: "clock")
                } else {
                    Text("Включи «Risora Safari» в настройках Safari и разреши доступ к YouTube. Затем открой YouTube в новой вкладке на минуту и вернись в Risora.")
                }
                if model.state.usage?.record(source.id, on: Date())?.overrideSeconds != nil {
                    Text("Сегодня в отчёте используется введённый вручную итог.").font(.caption)
                }
            }
        }
    }
}

private struct ShortcutGuide: View {
    var body: some View {
        List {
            Section("YouTube в Safari · автоматически") {
                Text("Открой Настройки → Приложения → Safari → Расширения → Risora Safari. Включи расширение и разреши доступ к YouTube. Обнови уже открытые вкладки.")
                Text("Учитывается время, пока вкладка YouTube видна, включая поиск и паузу. Скрытые вкладки не учитываются. Итог обновляется при возвращении в Risora. Последние секунды могут потеряться, если Safari закроется.")
                Text("Чтобы остановить сбор, выключи расширение. История просмотров и названия роликов не сохраняются.")
            }
            Section("Другие сайты и браузеры") {
                Text("Для импорта со снимка нужна строка с адресом сайта. Время браузера целиком не подходит. Если на снимке видна лишь часть просмотров, не заменяй ею итог за день.")
            }
            Section("Для каждого выбранного приложения") {
                Text("1. В «Командах» открой «Автоматизация» → «+» → «Приложение». Выбери, например, VK.")
                Text("2. Выбери только «Открыто» и «Запуск немедленно». Создай пустую автоматизацию, найди «Начать замер в Risora», выбери VK и сохрани.")
                Text("3. Создай вторую автоматизацию для того же приложения. Выбери только «Закрыто» и «Завершить замер в Risora». Укажи VK и запуск немедленно.")
                Text("4. Открой VK на минуту, выйди и проверь время в Risora.")
            }
            Section("Что учитывается") {
                Text("Это оценка интервала между командами. Блокировка экрана, фоновое воспроизведение и пропущенные запуски могут исказить результат.")
                Text("Незакрытые интервалы и замеры дольше 12 часов в отчёт не попадают. Сверяй их с «Экранным временем» iPhone.")
            }
        }.navigationTitle("Как считать время")
    }
}

private struct UsageEditor: View {
    @ObservedObject var model: CycleViewModel
    let source: UsageSource?
    let day: Date
    @State private var name = ""
    @State private var website = false
    @State private var tracking = true
    @State private var pendingRemoval: UsageSource?
    @State private var manual = false
    @State private var minutes = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let duplicate = model.state.usage?.sources.contains { existing in
            guard existing.id != source?.id else { return false }
            if website && existing.website { return UsageLog.siteKey(existing.name) == UsageLog.siteKey(clean) }
            return existing.name.lowercased() == clean.lowercased()
        } == true
        Form {
            Section {
                if source == nil {
                    Picker("Тип", selection: $website) {
                        Text("Приложение").tag(false)
                        Text("Сайт").tag(true)
                    }.pickerStyle(.segmented)
                }
                TextField(website ? "Например, youtube.com" : "Название приложения", text: $name)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if duplicate { Text("Такое название уже есть").foregroundStyle(.orange) }
                if source != nil {
                    Toggle("Отслеживать время", isOn: $tracking)
                    if !tracking {
                        Text("Прошлые записи сохранятся.").font(.footnote).foregroundStyle(.secondary)
                    } else if !website {
                        Text("Для автоматического учёта настрой «Команды».").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                if let source, let row = model.state.usage?.record(source.id, on: day) {
                    LabeledContent(website ? "По замерам" : "По командам", value: UsageRank.label(row.measured))
                }
                Toggle("Указать итог за день", isOn: $manual)
                if manual {
                    TextField("Минуты за день", text: $minutes).keyboardType(.numberPad)
                    if let m = Int(minutes), (0...1440).contains(m) { Text(UsageRank.label(m * 60)).font(.caption) }
                }
            } header: { Text(CycleCalendar.label(day, format: "d MMM yyyy")) } footer: {
                Text("Итог заменяет замеры за весь этот день. Отключи его, чтобы снова видеть измеренное время.")
            }
            if let source, source.started != nil || source.missedStop {
                Button("Сбросить незавершённый замер") {
                    model.change { state in
                        if let i = state.usage?.sources.firstIndex(where: { $0.id == source.id }) {
                            state.usage?.sources[i].started = nil
                            state.usage?.sources[i].missedStop = false
                        }
                    }
                    dismiss()
                }
            }
            if let source {
                Section {
                    Button("Удалить из списка", role: .destructive) { pendingRemoval = source }
                }
            }
        }
        .modifier(RemoveUsageSource(model: model, pending: $pendingRemoval, onRemoved: { dismiss() }))
        .navigationTitle(source == nil ? "Добавить" : "Изменить")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let source else { return }
            name = source.name
            website = source.website
            tracking = !source.archived
            if let value = model.state.usage?.record(source.id, on: day)?.overrideSeconds {
                manual = true
                minutes = String(value / 60)
            }
        }
        .toolbar {
            if source == nil { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    if model.change({ state in
                        guard var log = state.usage else { throw CycleError.invalidData }
                        let id: UUID
                        if let source {
                            id = source.id
                            guard let i = log.sources.firstIndex(where: { $0.id == id }) else { throw CycleError.invalidData }
                            log.sources[i].name = clean
                            log.sources[i].archived = !tracking
                            if !tracking { log.sources[i].started = nil }
                        } else { id = log.addSource(name: clean, website: website) }
                        if manual || source != nil {
                            try log.setTotal(manual ? (Int(minutes) ?? 0) * 60 : nil, for: id, on: day)
                        }
                        state.usage = log
                    }) { dismiss() }
                }.disabled(clean.isEmpty || duplicate || (manual && !(0...1440).contains(Int(minutes) ?? -1)))
            }
        }
    }
}
