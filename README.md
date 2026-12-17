# AddonControl

**AddonControl** by Copper is a lightweight, zero-dependency World of Warcraft 3.3.5a (WotLK) in-game addon manager. Enable or disable addons, load Load-on-Demand addons on the fly, lock essential addons across all characters, manage account-wide profiles, monitor live memory (and optional CPU) usage, and export clean reports without logging out to the character selection screen.

![CLC_MAGE Panel](https://i.imgur.com/2abryqq.png)

---

## Downloading & Installing

1. **Download via the Code Button:** At the top of the GitHub page, click the green **`<> Code`** button and select **Download ZIP** from the dropdown menu.
2. **Download via Releases (Alternative):** Open the **Releases** section on the right side of the GitHub page, select the latest release, and download the attached `.zip` file.
3. **Install to Your AddOns Folder:** Extract the `.zip` into your World of Warcraft `Interface\AddOns` directory and ensure the folder is named **`AddonControl`** (remove any `-main` or `-master` suffix if GitHub added one).
4. **Upgrading from v1.0.1:** Delete the old single-file `AddonControl.lua` before dropping in the new modular files. Your existing SavedVariables (profiles, Always-Load locks, and minimap position) are preserved and migrated automatically.

---

## Opening AddonControl

Once in-game, you can open AddonControl in four ways:

* **ESC Game Menu:** Press **`ESC`** and click the **Addon Control** button directly below **Macros** (toggleable via `/ac gamemenu`).
* **Minimap Button:**
  * **Left-Click:** Toggle the main AddonControl window.
  * **Right-Click:** Toggle the Addon Report window directly (without opening the main window behind it).
  * **Left-Click & Drag:** Move the button around your minimap (supports both **Round** and **Square** minimap clamping).
  * Hovering displays your active profile, modified status, and pending reload count.
* **LibDataBroker (Optional):** If you use an LDB display addon (such as Titan Panel, Bazooka, or ChocolateBar), AddonControl automatically registers a launcher feed with zero hard dependencies.
* **Slash Commands:** Type **`/ac`** or **`/addoncontrol`** in chat. If another addon already uses `/ac`, AddonControl automatically avoids conflicts and binds only `/addoncontrol`.

### Slash Command Reference

| Command | Action |
| :--- | :--- |
| `/ac` | Toggle the main AddonControl window. |
| `/ac load <profile>` | Load a saved profile (case-insensitive). |
| `/ac save [profile]` | Save current addon selections to the active profile or a named profile. |
| `/ac profiles` *(or `list`)* | List all saved profiles with Active/Default tags. |
| `/ac report` | Open the Addon Report window directly. |
| `/ac minimap [show\|hide\|round\|square]` | Toggle minimap button visibility or set round/square clamping. |
| `/ac gamemenu` | Toggle the **Addon Control** button in the ESC Game Menu. |
| `/ac resetpos` | Reset all saved AddonControl window positions to screen center. |
| `/ac reload` *(or `rl`)* | Reload the UI (with a safety confirmation if in combat). |
| `/ac help` *(or `?`)* | Print the full command list in chat. |

---

## Managing Your Addons

All AddonControl windows are clamped to the screen and automatically remember their dragged positions.

* **Search & Status Filters:** Use the **Search** bar to filter instantly by addon title, folder name, author, or description notes (press `Esc` or click the clear button to reset). Use the quick filter buttons (**All**, **Enabled**, **Disabled**, **Locked**, **LoD**, **Pending**) to narrow large addon lists, with a live `Showing X / Y (Z loaded)` counter on the right.
* **Enable, Disable & Clickable Rows:** Click anywhere on a row (or its checkbox) to toggle an addon.
  * **Recursive Dependencies:** Enabling an addon automatically enables its full chain of required parent dependencies.
  * **Dependent Addon Warnings:** Disabling a core/parent addon warns if any locked Always-Load addon depends on it and prompts whether to disable its unlocked dependent addons together or only the selected addon.
* **Always-Load Lock (Padlock Icon):** Click the padlock icon on the left of any row—or **Shift-Click** the row—to lock it as **Always Load** (solid gold). Locked addons and their required dependencies stay enabled across every profile and character. AddonControl keeps itself permanently locked so you can never lock yourself out.
* **One-Click Load on Demand (`LoD`):** Unloaded Load-on-Demand addons display an inline **Load** button directly on their row so you can load them into memory immediately without reloading your UI.
* **Live Memory, CPU & Sorting:**
  * Click **Refresh** (top-left) to rescan live memory usage, or **Shift-Click Refresh** to run Lua garbage collection and rescan.
  * Click **Addon Name** to sort alphabetically (`A-Z` / `Z-A`), or click **Memory / Status** to rescan live usage and sort (`High-Low` / `Low-High`).
  * If WoW's `scriptProfile` CVar is enabled, total and per-addon **CPU usage** appear automatically alongside memory.
  * Displays accurate 3.3.5a load statuses (`Out of Date`, `Dependency Missing`, `Dependency Disabled`, `Corrupt`, `Load on Demand`, `Will Load on Reload`, `Will Unload`, and more).
* **Detailed Tooltips:** Hover over any row to see its folder name, author, version, live memory/CPU usage, description notes, color-coded **Required Dependencies** (Enabled, Disabled, or Missing), **Optional Dependencies**, and **Required By** dependents.
* **Bulk Controls, Revert & Combat-Safe Reload:**
  * **Enable All** and **Disable All** include confirmation popups to prevent accidental bulk toggles (Always-Load addons remain protected).
  * **Revert** restores all unlocked addons to the state they had when you logged in.
  * **Reload UI** dynamically displays the exact number of pending changes (`Reload UI (N)`) and asks for confirmation if clicked while in combat.

---

## Profiles & Addon Reports

### Addon Profiles

Profiles let you save and switch between character- or role-specific addon setups. Unsaved tweaks to an active profile display an orange **`(Modified)`** tag in the profile bar.

* **Creating a Profile:** Set your checkboxes, click **New Profile**, enter a name, and click **Save**. Names are validated against invalid WoW escape sequences, and duplicate names prompt before overwriting.
* **Managing Existing Profiles:** Pick a profile from the **Profile** dropdown and click **Profile Actions...** to open the Profile Options panel (showing the profile's addon count and Active/Default badges). From there you can:
  * **Load Profile** (applies selections and required dependencies)
  * **Save Current Addons to Profile**
  * **Rename Profile...**
  * **Clone Profile...**
  * **Set as Default Profile**
  * **Delete Profile**
* **Account-Wide Default Profile:** Click the **Star icon** next to the dropdown (or use Profile Options) to designate your fallback profile. Unassigned characters automatically receive this profile on login and are only prompted to reload if their addons actually need to change.

### Exporting an Addon Report

Click **Report...** at the bottom of the main window, right-click the minimap icon, or type `/ac report` to generate a read-only, copy-ready report.

* **Scope Options:** Choose between **All Loaded Addons** (default, matching actual live memory usage) or **Active Profile Only**.
* **Read-Only Protection:** Typing accidentally inside the box won't corrupt your report. Use **Refresh** to rescan live stats or **Select All** before pressing **`Ctrl+C`**.

| Format | Description |
| :--- | :--- |
| **Default Text** | Clean plain-text summary table with profile, scope, counts, memory (and CPU if enabled), and lock status. |
| **Discord** | Monospace fixed-width columns inside a `text` code block for crisp alignment in Discord, with a character count and a warning if output exceeds Discord's 2,000-character limit. |
| **Tab-Delimited (Excel KB)** | Tab-separated table exporting all memory values in uniform numeric **KB** (plus `CPU (ms)` when enabled) so spreadsheet sorting and `SUM()` formulas work cleanly in Excel or Google Sheets. |

---

## Changelog

### v1.1.0
#### Added
* **Modular Architecture:** Split the addon into six clean modules (`Core.lua`, `Profiles.lua`, `UI_Profiles.lua`, `UI_Report.lua`, `UI_Main.lua`, `Integration.lua`) using native 3.3.5a file varargs and a one-time static metadata cache.
* **Search & Status Filters:** Added live search (title, folder, author, notes) and six filter toggles (`All`, `Enabled`, `Disabled`, `Locked`, `LoD`, `Pending`) with a live showing/loaded counter.
* **One-Click Load on Demand:** Added an inline **Load** button on unloaded LoD addon rows to load them mid-session via `LoadAddOn()`.
* **Full-Row Interactions:** Left-click any row to toggle enable/disable; Shift-click any row to toggle the Always-Load padlock.
* **Profile Rename & Clone:** Added **Rename Profile...** and **Clone Profile...** actions plus profile addon counts and name sanitization.
* **Revert & Safety Guardrails:** Added a **Revert** button (restores login state), confirmations for **Enable All** / **Disable All**, duplicate profile overwrite confirmation, reverse-dependency prompts when disabling parent addons, and a combat confirmation before **Reload UI**.
* **ESC Game Menu & Optional LDB:** Injected an **Addon Control** button into the 3.3.5a ESC menu and added zero-dependency `LibDataBroker-1.1` launcher support.
* **Expanded Slash Commands:** Added `load`, `save`, `profiles`, `report`, `minimap [show|hide|round|square]`, `gamemenu`, `resetpos`, `reload`, and `help` subcommands.
* **Window & Minimap Polish:** Clamped all frames to the screen, persisted dragged window positions, added round/square minimap clamping, added a **Refresh** button (with Shift-click garbage collection), and surfaced CPU usage automatically when `scriptProfile` is enabled.
* **Report Upgrades:** Added **All Loaded Addons** vs. **Active Profile Only** scope toggle, read-only EditBox protection, **Select All** / **Refresh** buttons, fixed-width Discord table alignment with 2,000-char warning, and uniform numeric KB export for Excel/Sheets.

#### Changed
* Removed the permanently disabled **Back** button from the main window.
* Synchronized the Profile dropdown, Default Star icon, and **Profile Actions...** panel so selecting a profile in the dropdown no longer jumps straight into a popup or mismatches the Star button.
* Right-clicking the minimap button now toggles the Report window standalone without opening the main window behind it.
* Clicking the **Memory / Status** column header now rescans live memory usage before sorting.
* Replaced the sticky reload flag with a dynamic pending-change counter (`Reload UI (N)`).
* Added `## DefaultState: enabled` to `AddonControl.toc`.

#### Fixed
* Eliminated the `"Custom"` sentinel bug that broke Profile Actions, Load, Save, and Default Star behavior after deleting an active profile (existing SavedVariables are migrated automatically).
* Fixed the false **"Reload UI"** prompt on first install and on alts whose addons already match the default profile.
* Made dependency enabling truly recursive with cycle protection and verified dependency existence before enabling or locking.
* Fixed 3.3.5a `GetAddOnInfo()` failure reason display using localized `_G["ADDON_" .. reason]` strings instead of only checking `"MISSING"`.
* Fixed `StaticPopup_Show` data passing compatibility for stock 3.3.5a clients.
* Stopped unconditionally calling `EnableAddOn()` on every loaded addon during `PLAYER_LOGIN`.
* Fixed missing loaded addons in Reports and mixed KB/MB unit sorting in Tab-Delimited exports.

### v1.0.1
* Initial release with in-game addon toggling, Always-Load padlock protection, account-wide profiles with default fallback, memory usage display/sorting, minimap button, `/ac` conflict detection, and Default / Discord / Tab-Delimited addon reports.
