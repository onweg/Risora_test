// Measure the foreground tab only. Send no page URLs, titles or video information.
(() => {
    if (window !== window.top) return;
    let since = null;
    let timer = null;

    function flush() {
        if (since === null) return;
        const end = Date.now();
        const start = since;
        since = end;
        // Don't count long periods when iOS suspended this document.
        if (end <= start || end - start > 20000) return;
        browser.runtime.sendMessage({start, end}).catch(() => {});
    }

    function pause() {
        flush();
        since = null;
        clearInterval(timer);
        timer = null;
    }

    function sync() {
        if (document.visibilityState !== "visible") return pause();
        if (since !== null) return;
        since = Date.now();
        timer = setInterval(() => {
            if (document.visibilityState === "visible") flush();
            else pause();
        }, 15000);
    }

    document.addEventListener("visibilitychange", sync);
    window.addEventListener("pagehide", pause);
    window.addEventListener("pageshow", sync);
    sync();
})();
