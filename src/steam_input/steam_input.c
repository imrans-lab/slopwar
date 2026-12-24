// Lets the game see controllers that Steam Input presents, such as the Steam Controller.
//
// Steam shows them as a virtual Xbox pad. Godot's controller code (SDL) hides that pad from
// programs Steam did not launch, unless this environment variable is set. A script would set it
// too late, because Godot looks for controllers right after loading server extensions.

#if defined(_WIN32)
#include <windows.h>
#else
#define _POSIX_C_SOURCE 200809L
#include <stdlib.h>
#endif
#include <stddef.h>
#include <stdio.h>

#include "gdextension_interface.h"

#define SETTING "SDL_GAMECONTROLLER_ALLOW_STEAM_VIRTUAL_GAMEPAD"

#if defined(_WIN32)
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif

// Keeps any value the player or Steam already chose.
static int allow_steam_pads(void) {
#if defined(_WIN32)
    return GetEnvironmentVariableA(SETTING, NULL, 0) != 0 || SetEnvironmentVariableA(SETTING, "1");
#else
    return setenv(SETTING, "1", 0) == 0;
#endif
}

static void initialize(void *userdata, GDExtensionInitializationLevel level) {
    (void)userdata;
    if (level == GDEXTENSION_INITIALIZATION_SERVERS && !allow_steam_pads()) {
        fprintf(stderr, "Could not set %s. Steam controllers may not work.\n", SETTING);
    }
}

static void deinitialize(void *userdata, GDExtensionInitializationLevel level) {
    (void)userdata;
    (void)level;
}

EXPORT GDExtensionBool steam_input_init(GDExtensionInterfaceGetProcAddress get_proc_address,
        GDExtensionClassLibraryPtr library, GDExtensionInitialization *initialization) {
    (void)get_proc_address;
    (void)library;
    initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SERVERS;
    initialization->userdata = NULL;
    initialization->initialize = initialize;
    initialization->deinitialize = deinitialize;
    return 1;
}
