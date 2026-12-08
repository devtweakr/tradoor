/// <reference lib="deno.ns" />
import { assertEquals, assert } from 'jsr:@std/assert@1';
import { initDesktopMode, isDesktopMode, resetDesktopMode, useDesktopMode } from './desktop-mode.ts';
import { api } from './api.ts';

const originalHealth = api.health;

Deno.test({
    name: 'desktop-mode signal: returns false when server is not in desktop mode',
    async fn() {
        api.health = async () => ({ ok: true, db: true, localMode: false, desktopMode: false });
        resetDesktopMode();
        const result = await initDesktopMode();
        assertEquals(result, false);
        assertEquals(isDesktopMode(), false);
        assertEquals(useDesktopMode(), false);
        api.health = originalHealth;
    },
});

Deno.test({
    name: 'desktop-mode signal: returns true when server is in desktop mode',
    async fn() {
        api.health = async () => ({ ok: true, db: true, localMode: false, desktopMode: true });
        resetDesktopMode();
        const result = await initDesktopMode();
        assertEquals(result, true);
        assertEquals(isDesktopMode(), true);
        assertEquals(useDesktopMode(), true);
        api.health = originalHealth;
    },
});

Deno.test({
    name: 'desktop-mode signal: caches the result',
    async fn() {
        let callCount = 0;
        api.health = async () => {
            callCount++;
            return { ok: true, db: true, localMode: false, desktopMode: true };
        };
        resetDesktopMode();
        await initDesktopMode();
        assertEquals(callCount, 1);
        await initDesktopMode();
        assertEquals(callCount, 1); // Should not call again due to cache
        assertEquals(isDesktopMode(), true);
        api.health = originalHealth;
    },
});

Deno.test({
    name: 'desktop-mode signal: resetDesktopMode clears the cache',
    async fn() {
        api.health = async () => ({ ok: true, db: true, localMode: false, desktopMode: true });
        resetDesktopMode();
        await initDesktopMode();
        assertEquals(isDesktopMode(), true);
        resetDesktopMode();
        assertEquals(isDesktopMode(), false);
        api.health = originalHealth;
    },
});