# 📋 Changelog

[简体中文](../CHANGELOG.md) | **English**

This project follows [Semantic Versioning](https://semver.org/) and uses change
categories based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## 🚧 [Unreleased]

## 🎉 Version [1.2.4] - 2026-12-06

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.2.4-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; intended for review, development, or source execution and requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.2.4-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, a fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no AutoHotkey installation and is intended for long-term use after full extraction.

---

### ✨ Added

- **Lightweight rolling diagnostic log:** Added persistent diagnostic logging in the application data directory (`diagnostics.jsonl`, rotating automatically at 256 KB) that records startup/shutdown, power suspend/resume, session lock/unlock, watchdog sleep-gap recovery, and error or warning events without adding disk overhead to normal input hot paths.

---

### 🚀 Improvements

- **Cold-start resource preloading and instant auxiliary windows:** Preload window icons, frequently used Lucide SVG icons, shared GDI+ resources, the RichEdit editor control, installed font dropdown labels, and scheduled-task/driver status during startup, and keep prebuilt standby instances for Settings, Support Info, Help, and About (replenished automatically after closing) to eliminate visible lag when opening secondary windows or switching tabs.
- **Runtime and UI efficiency:** Disabled unnecessary high-frequency mouse-move Raw Input packets outside active observation windows and reused packet buffers, SVG path normalization caches, hash-digest algorithm providers, theme palette objects, and hotkey match models to reduce allocations and CPU usage.

---

### 🐛 Fixed

- **Modern Standby (S0) resume recovery and main-thread anti-freeze wait:** Registered desktop suspend/resume notifications and added a system-time gap watchdog so waking from Modern Standby without session unlock automatically refreshes Interception device filters, clears stuck states, and rebuilds low-level input and Keystroke OSD hooks; replaced blocking process waits during syntax checking, script worker management, and capture-guard lifecycle with non-reentrant waits that pump hook messages and Interception polling so filtered keyboards and mouse hooks stay responsive.
- **Shift IME toggle with active CapsLock:** Improved the first built-in script (`LShift/RShift: Chinese/English IME toggle`) so tapping either Shift key while CapsLock is active turns off CapsLock first and then switches cleanly to Chinese or English IME mode without key-repeat or held-modifier misdetection.
- **Dark-mode dropdown highlight contrast and non-expanding font picker:** Fixed poor text readability on selected and hovered items in dark-mode owner-drawn dropdown lists; fixed zeroed dropdown list heights that prevented the UI font selector in Settings from expanding and refreshed font caches automatically when system fonts change.
- **Capture drain, updater backup directory, and edge robustness:** Improved Interception key-release tracking during post-capture input drain, moved default Git source-update backups out of the helper directory into the system temp folder, and tightened input/runtime error handling.

---

## 🎉 Version [1.2.3] - 2026-11-20

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.2.3-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.2.3-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no separate AutoHotkey installation after full extraction.

---

### ✨ New

- **Keystroke OSD mouse button support:** Added non-blocking low-level hook listening and floating card display for mouse buttons, including Left, Right, Middle, and Side buttons (`LButton`, `RButton`, `MButton`, `XButton1`, `XButton2`). Fully supports single clicks, drags/holds, and combinations with keyboard modifiers (such as `Ctrl + LButton`, `Shift + RButton`, `Alt + MButton`, `Ctrl + Shift + XButton1`).

---

### 🐛 Fixed

- **Interception modifier prefix isolation protection:** Enhanced modifier prefix staging logic for multi-modifier rules by introducing contextual checks for `Shift`, `Ctrl`, and `Alt`. Isolated modifier presses are forwarded directly to the OS unless another required modifier is already held, resolving swallowed inputs, broken hold-to-drag/sprint/crouch, and mouse combination failures.
- **Copilot chord mapping to clean Win:** Improved staging during fast hardware Copilot chord sequences (`Win + Shift + F23 -> Win`) to prevent `Shift` leakage as `Shift + Win`, ensuring the resulting Win output participates cleanly in Windows shortcuts.

---

## 🎉 Version [1.2.2] - 2026-10-26

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.2.2-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.2.2-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no separate AutoHotkey installation after full extraction.

---

### 🐛 Fixed

- **Win chord sources mapped to Win:** Stage Interception modifier prefixes and rebuild a clean Win output when a chord such as `Win + Shift + F23 -> Win` matches, so it can participate in shortcuts such as `Win + L`; unmatched prefixes replay in their original order.
- **Chord mappings to Win preserving subsequent combinations:** In DirectHotkeyRuntime, specially handle Windows target keys when the source combination includes the Win key family by refreshing and pressing a clean Win key, ensuring subsequent key presses (such as the L key) successfully trigger Windows shortcut combinations.

---

### 🚀 Improvements

- **Interception prefix modifier staging and accurate replay:** Enhanced device-level multi-key chord modifier prefix handling by staging prefix keys before matching a combination, and replaying them strictly in their original order and state if unmatched, preventing normal keystrokes from being swallowed or reordered.
- **Device input serialization and runtime expansion:** Added `SendRuntimeKey` interface support to standardize key simulation and state tracking between runtime logic and the driver layer.

---

## 🎉 Version [1.2.1] - 2026-10-24

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.2.1-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.2.1-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no separate AutoHotkey installation after full extraction.

---

### 🐛 Fixed

- **Combination keys remapped to Windows key:** Fixed an issue where mapping a combination key (e.g., `Ctrl + A`, `Alt + Space`) to the Windows key failed to open the Start menu or trigger Win key actions due to held trigger modifiers.
- **Trigger modifier contamination in combo-to-single mappings:** Fixed an issue where combo-to-single mappings (e.g., `Ctrl + 1 -> F1`, `Ctrl + A -> B`) leaked held physical modifiers into the output.
- **List view custom-draw refresh during thumb scrolling:** Fixed custom cell background and text redraw flickering or stale rendering while dragging or releasing the vertical scrollbar thumb.

---

### 🚀 Improvements

- **Smart trigger modifier lifecycle management:** Automatically releases conflicting physical trigger modifiers before dispatching single target key events; prevents Start-menu suppression for Windows keys by avoiding immediate modifier bounce-back, while cleanly restoring held modifiers for standard keys.
- **Normalized simple rule generation:** Refined `RuleSpec.CreateFromCaptures` so combination sources are no longer assigned wildcard modifiers (`optional_modifiers: ["any"]`), preserving wildcard pass-through strictly for 1:1 single-key replacements.
- **Rule color state restoration on undo/redo:** Snapshot and restore custom rule tag colors during rule history undo and redo operations to prevent color metadata loss.

---

## 🎉 Version [1.2.0] - 2026-09-30

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.2.0-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.2.0-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no separate AutoHotkey installation after full extraction.

---

### ✨ Added

- **Real-time Key Visualizer (Keystroke OSD):** Added a floating on-screen display with smooth fade animations for pressed keys and key combinations; automatically detects and sorts standard keys, navigation and functional keys, and multi-key chords while filtering out standard typing letters, numbers, and solitary punctuation marks.
- **Visual styling and positioning customization:** Added a 3x3 anchor grid selector along with continuous X and Y axis offset stepper tracks; supports custom font sizes and display durations, five curated color presets plus custom hex and RGB background/text colors, and an in-dialog live preview button.
- **Quick-access controls:** Added a visualizer toolbar button with keyboard iconography in the main window, and synchronized real-time toggling from the system tray context menu.

---

### 🚀 Improvements

- **Settings layout and 3x3 grid interactions:** Redesigned the visualizer settings tab with clear hierarchy, slider-driven offset controls, and balanced spacing tuned for dark mode and high-DPI scaling.
- **Compact preview button:** Automatically calculates a compact, text-fitting button width with balanced horizontal padding and column centering, removing redundant whitespace.
- **Window and lifecycle recovery robustness:** Strengthened UI redraw and state recovery when restoring from minimized state or handling lifecycle events.

---

### 🐛 Fixed

- **3x3 grid cell hover stability:** Fixed an issue where cell text or active selection dots disappeared upon mouse hover during redraws.
- **Localization catalog alignment:** Pruned deprecated translation keys across all 12 localization catalogs to ensure strict synchronization.

---

## 🎉 Version [1.1.0] - 2026-09-25

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.1.0-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.1.0-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no separate AutoHotkey installation after full extraction.

---

### ✨ Added

- **Interception device rules:** Integrated the x64 DLL, driver status checks, installation and uninstallation, device-aware source capture, and a centralized device-rule runtime. Rules can match a physical keyboard or mouse when source-device distinction is enabled; unmatched input is passed through. Installing or uninstalling the driver requires administrator privileges and a Windows restart.
- **Empty target blocking:** A simple rule can leave its target key empty and use `block=true` to suppress the source key.

---

### 🚀 Improvements

- **Shortcut substitution:** A single target key is pressed and released with the source key so it can participate in subsequent Ctrl, Shift, Alt, and Win chords. When left/right modifier distinction is disabled, either source side matches and target modifiers consistently use the left side.
- **Creation and settings layout:** Refined labels, alignment, and visual states for simple rules and device and modifier controls; improved scope-column sizing, control visibility after resizing, and tooltips near screen edges.
- **Driver controls:** When the driver is ready, the Settings action changes to “Uninstall driver” and asks for confirmation before requesting administrator privileges; the uninstall button uses a deeper red to improve white-text readability on the dark interface.
- **AI device-rule guidance:** Generation, optimization, repair, and review now include Interception device numbering and driver prerequisites.

---

### 🐛 Fixed

- **Input lifecycle:** Tightened capture stopping and input cleanup. A held source key stays bound to one rule, and a once-only action does not retrigger when modifier state changes.
- **Device and list state:** Improved missing-driver feedback, batch pause and resume for device rules, and drawing after window size changes.

## 🎉 Version [1.0.2] - 2026-08-19

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.0.2-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; intended for review, development, or source execution and requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.0.2-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no AutoHotkey installation and is intended for long-term use after full extraction.

---

### ✨ Added

- **Interface scaling:** Appearance settings now offer 100%, 110%, 125%, 150%, 175%, and 200% scaling for text and controls across the main window, editor, settings, and auxiliary windows; changing the value reloads the application.
- **Undo for AI optimization:** After an AI optimization is applied in the editor, `Ctrl+Z` restores the pre-optimization content and `Ctrl+Shift+Z` reapplies it. Further manual edits return to the editor's own undo history.

---

### 🚀 Improvements

- **Readability and layout:** Increased undersized interface fonts and adjusted headers, labels, buttons, status areas, and dialogs to match. The main capture area now uses a shorter name field, equal-width Save and Clear buttons, and a dedicated full-width status region.
- **AI rule capability:** The model now receives fuller rule-block limits, AHK v2 runtime details, input timing guidance, managed lifecycle behavior, and local validation feedback. Generated scripts must include detailed comments that accurately describe the implementation, including during repair and review passes.
- **Settings commit behavior:** Connection testing uses the temporary AI values currently shown in the window without persisting them. All settings are committed only when Save is selected, so canceling cannot leave partial changes behind.
- **Interface previews:** Refreshed the dark and light main-window screenshots used by all thirteen README languages to match the current capture area, status bar, and list appearance.

---

### 🐛 Fixed

- **Wheel isolation:** Mouse-wheel and horizontal-wheel messages handled by child windows no longer propagate to their owner, preventing the background main window from scrolling while an editor, Settings, or dialog is active.
- **Capture and shortcuts:** `Ctrl+N` now creates a rule even when no main-list item is selected. Selecting Clear during capture ends the capture and clears the value instead of recording the left mouse button.
- **Long status rendering:** Long status messages after adding or editing a rule now wrap inside their own bottom region without clipping, overlap, or button artifacts during resize, theme refresh, or dynamic layout updates.
- **Scaling and drawing stability:** Fixed repeated control scaling, font measurement, rounded-button geometry, list-column widths, dialog regions, and minimum-window sizing at custom scales, and completed cleanup of scaled GDI font resources.
- **Built-in rule integrity:** Release packages now include the built-in rules actually present in the release commit, while the build verifies complete rule markers and matching package counts.

## 🎉 Version [1.0.1] - 2026-08-15

### 📦 Release Assets

- **`fonts.zip` (optional font package):** Provides Noto fallback UI fonts for installation into Windows; it is not required to run the application.
- **`key-mouse-remapper-assistant-1.0.1-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets other than fonts, all thirteen README languages, bilingual changelogs, tests, and build tools; intended for review, development, or source execution and requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.0.1-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets other than fonts, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no AutoHotkey installation and is intended for long-term use after full extraction.

---

### ⚠️ Important Notes

- **Font loading changed:** Program packages no longer include or privately load fonts. To retain the Noto fallback appearance, download the optional font package and install the fonts into Windows.

---

### 🚀 Improvements

- **Release verification pipeline:** Restored Windows GitHub Actions CI, reused verified locked toolchain and font assets, and fully validates the GUI, portable package, and source package on `main` changes so official assets continue through the same release gate.
- **Interface preview documentation:** All thirteen README languages now show the dark and light main windows on separate rows so both themes can be viewed clearly before download.
- **Separate font package:** Runtime font selection now uses only Windows-installed families; source and portable packages exclude fonts, while CI and release builds restore and deliver them through the separate `fonts.zip`.

---

### 🐛 Fixed

- **Tray icon startup:** The application now hides and recreates its tray icon during startup to retry registration after the Explorer notification area becomes ready, fixing occasional cases where the assistant was running without a visible tray icon.
- **Shortcut recognition:** Shortcut target comparison now expands Windows 8.3 short paths before matching, preventing the same entry from being misidentified under different long- and short-path forms and reducing unnecessary Desktop or Start Menu shortcut reconstruction and validation failures.

## 🎉 Version [1.0.0] - 2026-08-14

### 📦 Release Assets

- **`key-mouse-remapper-assistant-1.0.0-source.zip` (complete source package):** Includes runnable AHK source, application modules, assets, all thirteen README languages, bilingual changelogs, tests, and build tools; intended for review, development, or source execution and requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-1.0.0-windows-x64.zip` (complete portable package, recommended):** Includes the compiled EXE, editable mapping source, all thirteen README languages, bilingual changelogs, licenses, application modules, UI assets, fixed AutoHotkey v2.0.26 x64 runtime, and matching source archive; requires no AutoHotkey installation and is intended for long-term use after full extraction.

---

### ⚠️ Important Notes

- **Upgrading from 0.x:** Version 1.0.0 replaces the execution core with in-process rule blocks and isolated managed scripts and tightens accepted RuleSpec fields. Back up `键鼠重映射小助手.ahk` and `%APPDATA%\KeyMouseRemapperAssistant` before upgrading. The updater preserves the existing `@mapping` region, but a legacy structure that fails validation must be adjusted or regenerated in the 1.0.0 editor; the backup remains available for manual recovery.

---

### ✨ Added

- **Two rule runtime forms:** Added 18 built-in rules comprising 13 rule blocks and 5 managed scripts. Rule blocks hot-apply through AutoHotkey `Hotkey()` in the main process; managed scripts run in isolated AHK v2 processes and can use multiple hotkeys, state, timers, custom functions, and external calls.
- **Unified AI generation and optimization:** Generation no longer asks users to choose a form. AI receives the real rule-block boundary and full AHK v2 capability and decides the form itself. Optimization reviews syntax-highlighted code with changed-line highlighting, while generated content opens directly in the editor.
- **Local AI-result safeguards:** Added wrapper extraction, common field-alias and value-shape normalization, key-name correction, unknown-field checks, RuleSpec semantic validation, and AHK v2 syntax and startup validation for managed scripts. Failures retain the original rule and last request.
- **Dedicated input-capture path:** Added a capture-only input-guard process that suppresses keyboard, system-key, mouse-button, and wheel input and forwards a private event copy to the capture session. Consumer Control HID decoding makes common browser, media, volume, and launch keys recordable.
- **Complete rule management:** Added multi-selection batch drag ordering, pause/resume, deletion, code editing, rule-package import and export, transactional history, undo and redo, and seven sequence-dot colors.
- **Code editor:** Added RuleSpec and AHK v2 syntax highlighting, changed-line highlighting, error navigation, `Ctrl+Z` undo, `Ctrl+Shift+Z` redo, `Ctrl+Y` line deletion, and fixed two-line wheel scrolling.
- **Localization and themes:** Added Simplified Chinese, Traditional Chinese for Hong Kong and Taiwan, English, Japanese, Vietnamese, Korean, Spanish, French, Brazilian Portuguese, Russian, German, and Italian, plus Follow system, light, and dark themes.
- **System integration and updates:** Added desktop and Start Menu shortcuts, scheduled startup, elevated execution by default, startup update checks, manual updates, and rollback flows for portable, Git source, and ordinary source editions.
- **Events and help:** Added event viewing, filters, pause, clear, JSONL export, an in-app guide, About, issue feedback, and donation entry points.

---

### 🚀 Improvements

- **Visible response first:** Saving an edited managed script now closes the editor and updates the list before applying the worker in the background. A new script checks that placeholder text was replaced before showing execution confirmation.
- **Stable main-list updates:** Selection, tray activation, pause, save, and background application update only affected rows and status text, reducing full-window repaint, native rectangular selection fallback, stale text, and indefinitely pending application status.
- **List interaction:** Sequence, status, and scope columns center their content; left-aligned columns use consistent padding. Overflow tooltips use actual text width, and wheel scrolling interpolates smoothly according to input speed.
- **Code persistence:** Mapping writes now share cross-process locking, snapshot comparison, atomic replacement, and transactional history; deletion, ordering, pause, editing, and imports no longer own conflicting refresh paths.
- **AI progress:** Request timeouts are substantially longer, while status text identifies connection, response wait, parsing, normalization, and validation stages with current elapsed time.
- **Release privacy boundary:** Portable and source editions carry all built-in rules from the release commit but reject `settings.ini`, `runtime.ini`, `rule-appearance.json`, `window-layout.ini`, and the build computer's AI address, key, model, and custom prompts.

---

### 🐛 Fixed

- **Immediate rule application:** Fixed transient incorrect list content after save, rules stuck in an applying state, a second edit reporting missing mapping code, and stale background callbacks overwriting newer state.
- **Window recovery and selection painting:** Fixed tray activation of an already visible window reverting selection to a native rectangle, occasional inability to restore from the taskbar or tray, and row content disappearing until hovered.
- **Input capture:** Fixed capture-guard startup failure, active mappings racing the recorder, mappings resuming too early, and failure to drain physical key releases.
- **Rule execution edges:** Fixed risks around chords, holds, releases, source suppression, deferred passthrough, left/right modifiers, and script pause or exit cleanup that could cause stuck keys, duplicate execution, or ineffective release.
- **AI compatibility:** Fixed common model output such as scalar array fields, `condition.application`, `from.key.event`, action shorthands, and non-AHK key names being rejected immediately. Unambiguous cases are normalized before genuinely unsupported behavior is blocked.
- **Light and dark UI:** Fixed insufficient light-theme contrast in buttons, icons, tooltips, previews, QR codes, and warning icons, and prevented light-theme work from turning dark-theme icons white.
- **Editor interaction:** Fixed select-all flashes while opening, RichEdit formatting entering the undo stack, unexpected shortcut behavior, ignored mouse-wheel input, and expanded error text hiding action buttons.

## 🎉 Version [0.1.1] - 2026-07-31

### 📦 Release Assets

- **`key-mouse-remapper-assistant-0.1.1-source.zip` (complete source package):** Includes the AHK source, modules, tests, build tools, documentation, and assets from that release and requires AutoHotkey v2 x64.
- **`key-mouse-remapper-assistant-0.1.1-windows-x64.zip` (complete portable package):** Includes the compiled EXE, AutoHotkey v2.0.26 x64 runtime, source, modules, documentation, assets, and licenses from that release.

---

### 🚀 Improvements

- **Two-edition releases:** Standardized formal releases on complete portable and source ZIPs.
- **Main window and tray:** Added quiet tray startup and instance handoff for Show, Reload, and Exit actions.
- **Event-stream performance:** Stopped recording high-frequency mouse-move packets by default while preserving keyboard, button, wheel, and device events.

---

### 🐛 Fixed

- **Local time and window state:** Fixed event timestamps, reload handoff, list focus, and Settings layout.
- **Persistence and cleanup:** Bounded persistent reads, retained atomic writes, and aggregated window-resource cleanup errors.

## 🎉 Version [0.1.0] - 2026-07-31

### 📦 Release Assets

- **`key-mouse-remapper-assistant-0.1.0-windows-x64.zip` (complete Windows x64 package):** Includes the original compiled application, editable source, runtime modules, documentation, assets, licenses, and fixed AutoHotkey v2.0.26 x64 runtime.
- **`SHA256SUMS.txt` (checksum list):** Records the 0.1.0 Windows ZIP and packaged main EXE digests; it is not an executable program.

---

### ✨ Added

- **Initial rule system:** Added Raw Input device observation, RuleSpec v2 rules, a supervised input process, rule packages, event recording, and diagnostics.
- **Initial GUI:** Added the main list, input capture, Settings, tray behavior, light/dark controls, and basic Chinese and English documentation.

---

### 🚀 Improvements

- **Product and data location:** Standardized product identifiers and `%APPDATA%\KeyMouseRemapperAssistant`.
- **Release compatibility:** Locked AutoHotkey and build tools and aligned UTF-8 behavior across Windows PowerShell 5.1 and PowerShell 7.

[Unreleased]: https://github.com/realSilasYang/key-mouse-remapper-assistant/compare/v1.2.4...HEAD
[1.2.4]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.2.4
[1.2.3]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.2.3
[1.2.2]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.2.2
[1.2.1]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.2.1
[1.2.0]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.2.0
[1.1.0]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.1.0
[1.0.2]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.0.2
[1.0.1]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.0.1
[1.0.0]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v1.0.0
[0.1.1]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v0.1.1
[0.1.0]: https://github.com/realSilasYang/key-mouse-remapper-assistant/releases/tag/v0.1.0
