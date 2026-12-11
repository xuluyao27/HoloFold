# Localization

HoloFold ships in eight languages: Simplified Chinese (the source language), Traditional Chinese, English, Japanese, Korean, French, German and Spanish.

## How strings are stored

| File | Contents |
|---|---|
| `HoloFold/Localizable.xcstrings` | Every UI string. |
| `HoloFold/InfoPlist.xcstrings` | The camera permission prompt (`NSCameraUsageDescription`). |

Both are Xcode [String Catalogs](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog). The **key of each entry is the Simplified Chinese text itself**, exactly as written in the Swift source:

```swift
Toggle("网格", isOn: $model.showGrid)      // "Grid"
```

SwiftUI treats string literals passed to `Text`, `Toggle`, `Label`, `Button` and similar views as `LocalizedStringKey`, so no extra code is needed. Model types that carry titles (`HoloPreset.title`, `StancePreference.title`, `TrackingState.label`) declare them as `LocalizedStringKey` for the same reason.

> Do not "fix" the Chinese literals in the source by replacing them with English. They are the lookup keys. English text is the `en` translation in the catalog.

## How the in-app language switch works

The globe menu stores a language code in `@AppStorage("appLanguage")` (empty means "follow the system"). `ContentView` applies it to the whole view tree:

```swift
.environment(\.locale, languageCode.isEmpty ? .current : Locale(identifier: languageCode))
```

The system's per-app language setting (Settings > Apps > HoloFold > Language) also works, and is what applies when the in-app choice is *System Default*.

## Adding or changing a string

1. Write the Simplified Chinese text in the SwiftUI view.
2. Build the app. Xcode adds the new key to `Localizable.xcstrings` and marks it as needing translation.
3. Open the catalog in Xcode and fill in every language. All eight should reach 100%.
4. If you removed a string, delete its stale entry from the catalog.

## Adding a language

1. Open `Localizable.xcstrings` in Xcode, press **+** at the bottom of the language list and choose the language. Do the same in `InfoPlist.xcstrings`.
2. Translate every entry in both catalogs.
3. Add a case to `AppLanguage` in `HoloModel.swift`. The raw value is the language code and `nativeName` is the language's name written in that language:

   ```swift
   case it
   …
   case .it: "Italiano"
   ```

4. Run the tests. `ModelTests.testEveryInAppLanguageShipsInTheBundle` checks that every `AppLanguage` has a matching localization in the built app.
5. Mention the new language in both READMEs and in `CHANGELOG.md`.

## Translation guidelines

- Keep labels short. The control panel is at most 420 points wide and several controls share a row.
- Follow the platform's own terminology for the target language (for example, the wording Apple uses for "Import", "Language" and camera permissions).
- The camera permission text must keep its meaning: the camera is used to track eye position, frames are processed on the device, and nothing is saved or uploaded.
- Native speakers are very welcome to correct existing translations. Several were produced without native review.
