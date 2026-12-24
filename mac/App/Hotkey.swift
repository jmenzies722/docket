import AppKit
import Carbon.HIToolbox

/// One shortcut that works in every app. It needs no special permission, because it only ever hears its own keys.
@MainActor final class Hotkey {
    struct Choice { var name: String; var key: Int; var mods: Int }
    static let choices = [Choice(name: "⌥⇧ Space", key: kVK_Space, mods: optionKey | shiftKey), Choice(name: "⌃⌥ Space", key: kVK_Space, mods: controlKey | optionKey), Choice(name: "⌃⇧ Space", key: kVK_Space, mods: controlKey | shiftKey), Choice(name: "⌃⌥ T", key: kVK_ANSI_T, mods: controlKey | optionKey), Choice(name: "None", key: -1, mods: 0)]
    private(set) static var taken = false; private static var ref: EventHotKeyRef?, handler: EventHandlerRef?, pressed: () -> Void = {}
    static func use(_ n: Int, _ f: @escaping () -> Void) {
        pressed = f; if let r = ref { UnregisterEventHotKey(r); ref = nil }; taken = false; let c = choices[choices.indices.contains(n) ? n : 0]; guard c.key >= 0 else { return }
        if handler == nil { var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)); InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in Task { @MainActor in Hotkey.pressed() }; return noErr }, 1, &spec, nil, &handler) }
        taken = RegisterEventHotKey(UInt32(c.key), UInt32(c.mods), EventHotKeyID(signature: 0x444B_4554, id: 1), GetApplicationEventTarget(), 0, &ref) != noErr
    }
}
