# Omni Library

Omni Library is a prototype iOS 17+ reader for multiple websites. Add, edit, delete, and switch website rules in the app. Rules specify CSS selectors for lists, chapter directories, and text or image content, making them suitable for novels and some manga websites.

Rules are stored as JSON in the app's Application Support directory. The bundled [default rules](OmniLibrary/Resources/DefaultRules.json) include a UAA novel source.

## Getting started

1. Open `OmniLibrary.xcodeproj` in Xcode and run the app on an iOS simulator. For a physical device, configure your Apple development team and a unique bundle identifier.
2. Tap **Website Sources** in the upper-left corner. Tap **+** to add a source, or tap the edit button beside an existing source. Tap a source to select it; swipe left to delete one. At least one source must remain.
3. Enter the list URL and CSS selectors. For list and chapter links, `this` uses the item element's own `href`; other selectors are evaluated within each item. A search URL can contain `{keyword}`. Leave it empty if the source does not support search.
4. Configure the chapter item, title, and link selectors, then the text paragraph or image selector for the reading page. Reading-page selectors apply to the whole document. Images use the element's `currentSrc` or `src`.
5. If a website requires sign-in, tap the account icon in the upper-right corner and sign in or complete its verification in the built-in browser. Return to the app and reload. WebKit manages the website session.

## Site rule import

The **+** menu under **Website Sources** can import a limited subset of site rule JSON: a single site with CSS selectors, plain text, direct `href` and `src` attributes, and list, chapter, and image-page rules. Imported rules are converted to Omni Library's format; review the fields before saving.

Regular expressions, replacements, URL ID templates, pagination, multiple pages, JSONPath, function chains, and other advanced features are not supported. The importer rejects unsupported settings it recognizes.

## Current limitations

- Native reading currently follows a list → chapter directory → chapter flow. News and other sites without chapter directories can be opened in the built-in browser but do not yet have a native reading flow.
- Rule editing requires knowledge of the site's HTML and CSS selectors. The site must provide selectable HTML; delayed loading, pagination, verification, special image loading, or access restrictions may require additional work.
- Offline downloads, favorites, reading progress, rule export, and Omni Library JSON import are not yet available.
- End-to-end testing on live websites and physical devices has not been completed.

## Project structure and rule storage

- `App`: app entry point.
- `Models`: data models.
- `Services`: web loading, parsing, and rule storage.
- `Views`: app screens.
- `Resources/DefaultRules.json`: bundled initial rules.

At runtime, rules are saved to `Application Support/rules.json` in the app sandbox. Changes made in the app update this file, not the bundled defaults. App updates do not automatically overwrite existing user rules. Rules saved by earlier versions in UserDefaults are migrated on first launch and removed from UserDefaults only after the new file is written successfully.
