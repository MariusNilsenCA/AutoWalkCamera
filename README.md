# AutoWalkCamera

A World of Warcraft addon for gamepad players. While your character autowalks, the camera follows behind you.

## What it does

When your character is moving and you have released the left stick (autowalk / autorun), the addon waits a short moment and then changes these settings:

| CVar | Value | Effect |
|---|---|---|
| `GamepadCameraFollowOnStick` | `1` | Camera follows the character |
| `GamePadTankTurnSpeed` | `1` | Tank controls: left/right on the stick turns the character |
| `GamePadRunThreshold` | `0` | Always run, never walk |

Your old values are saved first. When autowalk ends, they are put back. Autowalk ends when you stop, or when you push the stick forward or back. Left and right on the stick don't end it.

- Autowalk on a flight path (taxi) doesn't count.
- Entering combat ends autowalk mode at once and puts your old values back. It doesn't start again until combat is over.
- If the game refuses to change a setting during combat, the addon puts the old value back as soon as combat ends.
- If you `/reload` or log out during autowalk, your old values are restored at the next login.

## Install

Copy the `AutoWalkCamera` folder into your game's `Interface/AddOns/` folder.

## Settings window

Type `/awcam` to open the settings window, or find **AutoWalkCamera** under **Options → AddOns**. Changes apply right away, even during autowalk.

| Option | Default | Meaning |
|---|---|---|
| Enable AutoWalkCamera | on | Off: the addon does nothing |
| Follow camera | on | Change `GamepadCameraFollowOnStick` during autowalk |
| Tank controls | on | Change `GamePadTankTurnSpeed` during autowalk |
| Always run | on | Change `GamePadRunThreshold` during autowalk |

## Commands

| Command | Effect |
|---|---|
| `/awcam` | Open the settings window |
| `/awcam status` | Show the state, the current values and the saved values |
| `/awcam help` | Show the command list |
| `/awcam tank` | Switch tank controls during autowalk on or off |
| `/awcam tank on` / `off` | Turn tank controls on or off |
| `/awcam debug` | Switch debug messages on or off |
| `/awcam axes` | Show the stick axis numbers (push the left stick for 4 seconds) |

## Advanced settings

You can change these values at the top of `AutoWalkCamera.lua`:

| Setting | Default | Meaning |
|---|---|---|
| `DEADZONE` | `0.25` | A stick push below this value counts as released |
| `LEFT_X`, `LEFT_Y` | `1`, `2` | Axis numbers of the left stick (check with `/awcam axes`) |
| `ENTER_DELAY` | `0.3` | Seconds of autowalk before the settings change |
| `EXIT_DELAY` | `0.3` | Seconds of stopping before the settings are restored |

## Install with WoWDeck (Steam Deck)

In WoWDeck, go to **Get Addons → Manual Install** and paste:

```
MariusNilsenCA/AutoWalkCamera
```

WoWDeck installs the latest release and finds updates by itself.

## Making a release

1. On GitHub, open **Releases → Draft a new release**.
2. Type a new tag such as `v1.0.1` and click **Create new tag**, then **Publish release**.
3. About a minute later, GitHub Actions attaches `AutoWalkCamera-v1.0.1-forever.zip` and a `release.json` to the release. WoWDeck needs these two files.
