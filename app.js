'use strict';
(() => {
    // FiveM can reload theme scripts when unrelated resources start/stop.
    if (window.cssChatTheme) window.cssChatTheme.dispose(true);
    const portraits = window.cssChatTheme?.portraits || new Map();
    const directPortraits = window.cssChatTheme?.directPortraits || new Map();
    const mutedSessions = new Set(window.cssChatTheme?.mutedSessions || []);
    const deletedIds = new Set(window.cssChatTheme?.deletedIds || []);
    const decorated = new WeakSet();
    const priorityTimers = new Set();
    let scheduled = false;
    let active = true;

    function applyPortrait(card, id) {
        const avatar = card?.querySelector('.css-avatar');
        if (!avatar) return;
        const direct = directPortraits.get(id);
        if (direct) {
            if (avatar.firstChild !== direct) avatar.replaceChildren(direct);
            return;
        }
        const url = portraits.get(id);
        if (!url || avatar.dataset.portrait === url) return;
        const image = document.createElement('img');
        image.alt = '';
        image.onload = () => {
            if (!active || !avatar.isConnected || portraits.get(id) !== url) return;
            avatar.dataset.portrait = url;
            avatar.replaceChildren(image);
        };
        image.onerror = () => console.warn(`[modern_chat] Could not render portrait for message #${id}`);
        image.src = url;
    }

    function loadPortraitImage(url) {
        return new Promise((resolve, reject) => {
            const image = new Image();
            image.alt = '';
            const timeout = setTimeout(() => finish(new Error('Image load timed out')), 2500);
            function finish(error) {
                clearTimeout(timeout);
                image.onload = null;
                image.onerror = null;
                if (error) reject(error);
                else resolve(image);
            }
            image.onload = () => finish();
            image.onerror = () => finish(new Error('Image could not be decoded'));
            image.src = url;
        });
    }

    function rememberPortrait(key, image) {
        if (!active || deletedIds.has(key)) return;
        if (portraits.has(key)) URL.revokeObjectURL(portraits.get(key));
        portraits.delete(key);
        directPortraits.delete(key);
        // A decoded image is kept even if CEF blocks reading cross-origin pixels.
        // When allowed, copy it into a self-contained PNG before the native slot is released.
        try {
            const canvas = document.createElement('canvas');
            canvas.width = image.naturalWidth;
            canvas.height = image.naturalHeight;
            canvas.getContext('2d').drawImage(image, 0, 0);
            const data = canvas.toDataURL('image/png');
            if (!data.startsWith('data:image/png;base64,')) throw new Error('Empty image');
            portraits.set(key, data);
        } catch (_) {
            directPortraits.set(key, image);
        }
        for (const cache of [portraits, directPortraits]) {
            while (cache.size > 100) {
                const oldest = cache.keys().next().value;
                if (cache === portraits) URL.revokeObjectURL(cache.get(oldest));
                cache.delete(oldest);
            }
        }
        scheduleUpdate();
    }

    async function loadCharacterPortrait(value) {
        const { id, txd, token, debug } = value || {};
        if (!Number.isSafeInteger(id) || id <= 0 || typeof txd !== 'string' || !/^[a-zA-Z0-9_-]+$/.test(txd)) return;
        if (typeof token !== 'string' || !/^\d+-\d+$/.test(token)) return;
        const key = String(id);
        const url = `https://nui-img/${txd}/${txd}?v=${token}`;
        if (debug) console.info(`[modern_chat] Loading portrait for message #${id}: ${txd}`);
        // Native texture URLs can be displayed by an img even when fetch is blocked.
        try {
            const image = await loadPortraitImage(url);
            rememberPortrait(key, image);
            return;
        } catch (imageError) {
            if (!active) return;
            const controller = new AbortController();
            const timeout = setTimeout(() => controller.abort(), 2500);
            try {
                const response = await fetch(url, { signal: controller.signal });
                if (!response.ok) throw new Error(`HTTP ${response.status}`);
                const blob = await response.blob();
                if (!blob.size || blob.size > 2 * 1024 * 1024) throw new Error('Invalid image size');
                const blobUrl = URL.createObjectURL(blob);
                try {
                    const image = await loadPortraitImage(blobUrl);
                    if (!active || deletedIds.has(key)) return;
                    if (portraits.has(key)) URL.revokeObjectURL(portraits.get(key));
                    directPortraits.delete(key);
                    portraits.set(key, blobUrl);
                    while (portraits.size > 100) {
                        const oldest = portraits.keys().next().value;
                        URL.revokeObjectURL(portraits.get(oldest));
                        portraits.delete(oldest);
                    }
                    scheduleUpdate();
                } finally {
                    if (portraits.get(key) !== blobUrl) URL.revokeObjectURL(blobUrl);
                }
            } catch (error) {
                console.warn(`[modern_chat] Headshot #${id} (${txd}) failed: ${imageError.message}; ${error.message}`);
            } finally {
                clearTimeout(timeout);
            }
        }
    }

    function updateMessages() {
        scheduled = false;
        if (!active) return;
        const messages = document.querySelector('.chat-messages');
        if (!messages) return;
        let previous = null;
        for (const row of messages.querySelectorAll('.msg')) {
            const card = row.querySelector('.css-card');
            // Some stock chat builds render internal control messages before
            // our listener receives them. Never decorate an empty control row.
            if (row.querySelector('.css-control')) {
                row.classList.add('css-suppressed');
                row.querySelector('.css-meta')?.remove();
                continue;
            }
            const content = row.cloneNode(true);
            content.querySelector('.css-meta')?.remove();
            if (!content.textContent.trim() && !content.querySelector('img')) {
                row.classList.add('css-suppressed');
                row.querySelector('.css-meta')?.remove();
                continue;
            }
            const id = card?.dataset.chatId;
            const session = card?.dataset.session;
            const suppressed = (id && deletedIds.has(id)) || (session && mutedSessions.has(session));
            row.classList.toggle('css-suppressed', Boolean(suppressed));
            if (!decorated.has(row)) {
                decorated.add(row);
                row.dataset.cssReceived ||= String(Date.now());
                if (!row.querySelector('.css-meta')) {
                    const meta = document.createElement('span');
                    meta.className = 'css-meta';
                    const time = document.createElement('time');
                    time.textContent = new Date(Number(row.dataset.cssReceived)).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false });
                    meta.append(time);
                    if (id && id !== '0') {
                        const number = document.createElement('span');
                        number.className = 'css-id';
                        number.textContent = `#${id}`;
                        meta.append(number);
                    }
                    row.append(meta);
                }
                const author = card?.querySelector('.css-author');
                if (author && !card.querySelector('.css-avatar')) {
                    const avatar = document.createElement('span');
                    avatar.className = 'css-avatar';
                    avatar.textContent = author.textContent.replace(/:\s*$/, '').trim().split(/\s+/).slice(0, 2).map(part => [...part][0] || '').join('').toUpperCase() || '?';
                    card.prepend(avatar);
                }
                if (!row.dataset.cssAnimated) {
                    row.dataset.cssAnimated = 'true';
                    row.classList.add('css-incoming');
                }
            }
            if (card && id && !suppressed) applyPortrait(card, id);
            if (card?.matches('.css-admin, .css-report') && !row.dataset.cssPriority) {
                row.dataset.cssPriority = 'true';
                const remaining = 5000 - (Date.now() - Number(row.dataset.cssReceived));
                if (remaining > 0) {
                    row.classList.add('css-priority');
                    const timer = setTimeout(() => { row.classList.remove('css-priority'); priorityTimers.delete(timer); }, remaining);
                    priorityTimers.add(timer);
                }
            }
            const grouped = !suppressed && session && session !== '0' && previous?.session === session && previous.kind === card.className && Number(row.dataset.cssReceived) - previous.received <= 30000;
            row.classList.toggle('css-grouped', Boolean(grouped));
            if (!suppressed) previous = card ? { session, kind: card.className, received: Number(row.dataset.cssReceived) } : null;
        }
        if (messages.closest('.chat-window')?.classList.contains('hidden') && messages.querySelector('.css-priority')) messages.scrollTop = messages.scrollHeight;
    }

    function scheduleUpdate() {
        if (scheduled || !active) return;
        scheduled = true;
        queueMicrotask(updateMessages);
    }

    function handleThemeMessage(event) {
        const data = event.data;
        if (data?.type === 'ON_UPDATE_THEMES' && !Object.hasOwn(data.themes || {}, 'modern_chat')) {
            dispose();
            return;
        }
        if (data?.type === 'ON_MESSAGE' && data.message?.cssChatControl) {
            const { action, value } = data.message.cssChatControl;
            // Control messages must not enter the native chat history.
            event.stopImmediatePropagation();
            if (action === 'portrait') {
                loadCharacterPortrait(value);
                return;
            }
            if (action === 'delete' && Number.isSafeInteger(value)) {
                const key = String(value);
                deletedIds.add(key);
                if (portraits.has(key)) URL.revokeObjectURL(portraits.get(key));
                portraits.delete(key);
                directPortraits.delete(key);
            }
            if (action === 'mute' && typeof value?.session === 'string') {
                if (value.muted) mutedSessions.add(value.session);
                else mutedSessions.delete(value.session);
            }
            scheduleUpdate();
        }
    }

    const observer = new MutationObserver(scheduleUpdate);
    observer.observe(document.body, { childList: true, subtree: true });
    window.addEventListener('message', handleThemeMessage, true);

    function dispose(preservePortraits = false) {
        active = false;
        observer.disconnect();
        window.removeEventListener('message', handleThemeMessage, true);
        for (const timer of priorityTimers) clearTimeout(timer);
        if (!preservePortraits) {
            for (const url of portraits.values()) URL.revokeObjectURL(url);
            portraits.clear();
            directPortraits.clear();
        }
        for (const row of document.querySelectorAll('.msg')) {
            row.classList.remove('css-incoming', 'css-priority', 'css-grouped', 'css-suppressed');
            row.querySelector('.css-meta')?.remove();
            row.querySelector('.css-avatar')?.remove();
            delete row.dataset.cssPriority;
        }
    }
    window.cssChatTheme = { dispose, mutedSessions, deletedIds, portraits, directPortraits };
    scheduleUpdate();
})();
