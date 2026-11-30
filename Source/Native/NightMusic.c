#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#include <wchar.h>

static HMODULE module_handle;

BOOL WINAPI DllMain(HINSTANCE module, DWORD reason, LPVOID reserved) {
    (void)reserved;
    if (reason == DLL_PROCESS_ATTACH) {
        module_handle = module;
        DisableThreadLibraryCalls(module);
    }
    return TRUE;
}

/* Lua supplies true as the only argument. Returning one preserves that value
   on success. Returning zero on a playback failure gives Lua nil. */
__declspec(dllexport) int night_play(void *state) {
    (void)state;
    WCHAR path[2048];
    DWORD count = GetModuleFileNameW(module_handle, path, 2048);
    if (!count || count >= 2048) return 0;
    WCHAR *name = wcsrchr(path, L'\\');
    if (!name || name - path + 11 >= 2048) return 0;
    wcscpy(name + 1, L"Night.wav");
    return PlaySoundW(path, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT) ? 1 : 0;
}

__declspec(dllexport) int night_stop(void *state) {
    (void)state;
    PlaySoundW(NULL, NULL, 0);
    return 0;
}
