/**
 * Desktop mode signal: true when the server runs with TRADOOR_DESKTOP_MODE=true.
 * In desktop mode, every browser id is its own account — no Telegram sign-in needed.
 */
import { createSignal, onMount } from 'solid-js';
import { api } from './api';

let _desktopMode: boolean | null = null;
const [desktopMode, setDesktopMode] = createSignal(false);

/** Read once on mount, then cache. */
export function useDesktopMode(): boolean {
    onMount(async () => {
        if (_desktopMode === null) {
            await initDesktopMode();
        }
    });
    return desktopMode();
}

/** Initialize desktop mode by fetching /api/health. Can be called directly (e.g. in tests). */
export async function initDesktopMode(): Promise<boolean> {
    if (_desktopMode !== null) return _desktopMode;
    const health = await api.health();
    _desktopMode = health.desktopMode ?? false;
    setDesktopMode(_desktopMode);
    return _desktopMode;
}

/** Synchronous read: returns true if desktop mode is confirmed, or if the signal is already true. */
export function isDesktopMode(): boolean {
    return _desktopMode === true || desktopMode();
}

/** Reset cache (for tests). */
export function resetDesktopMode(): void {
    _desktopMode = null;
    setDesktopMode(false);
}