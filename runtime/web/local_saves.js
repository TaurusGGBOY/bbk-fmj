// This bridge never sends a save over the network. Godot owns IDBFS writes.
// Check the exact bytes through a second, read-only transaction after sync.
window.fmjLocal = (() => {
    const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
    function read(path) {
        return new Promise((resolve, reject) => {
            const open = indexedDB.open('/userfs');
            open.onupgradeneeded = () => open.transaction.abort();
            open.onerror = () => reject(open.error);
            open.onsuccess = () => {
                const db = open.result;
                try {
                    const store = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA');
                    const req = store.get(path);
                    req.onerror = () => reject(req.error);
                    req.onsuccess = () => resolve(req.result && new TextDecoder().decode(req.result.contents));
                } catch (e) {
                    reject(e);
                } finally {
                    db.close();
                }
            };
        });
    }
    const writes = new Map();
    async function verify(path, raw, complete) {
        const task = {};
        writes.set(path, task);
        let matched = false;
        try {
            for (let n = 0; n < 36; n++) {
                await delay(250);
                if (writes.get(path) !== task) return;
                if (await read(path) === raw) {
                    matched = true;
                    break;
                }
            }
        } catch (_) {
            // Disabled or inaccessible IndexedDB. Offer a download instead.
        }
        if (writes.get(path) === task) {
            writes.delete(path);
            complete(path, matched);
        }
    }
    function choose(maxBytes, complete) {
        const input = document.createElement('input');
        input.type = 'file';
        input.accept = '.json,application/json';
        input.onchange = async () => {
            const file = input.files[0];
            if (!file) return;
            let text = '';
            if (file.size <= maxBytes) {
                try {
                    text = new TextDecoder('utf-8', {fatal: true}).decode(await file.arrayBuffer());
                } catch (_) { /* Reject unreadable or malformed files. */ }
            }
            complete(text);
        };
        input.click();
    }
    return {verify, choose};
})();
