const allowedSites = new Set(["youtube.com", "www.youtube.com", "m.youtube.com"]);
browser.runtime.onMessage.addListener((message, sender) => {
    if (!sender.url || sender.tab?.incognito || sender.frameId > 0) return;
    const url = new URL(sender.url);
    if (url.protocol !== "https:" || !allowedSites.has(url.hostname)) return;
    const {start, end} = message;
    if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) ||
        end <= start || end - start > 20000) return;
    return browser.runtime.sendNativeMessage("com.onweg.risora", {start, end});
});
