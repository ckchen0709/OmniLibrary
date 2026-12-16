# Omni Library

Omni Library is a prototype iOS 17+ reader for multiple websites. Add, edit, delete, and switch website rules in the app. Rules specify CSS selectors for lists, chapter directories, and text or image content. Image sources can use native image rendering or open chapter pages in the website reader, which shares the WebKit sign-in session and uses the configured comic container selector to show only rendered comic pages. A loading indicator remains visible until a rendered page is ready.

Rules are stored as JSON in the app's Application Support directory. The app requires a local `OmniLibrary/Resources/DefaultRules.json` file; this file is excluded from Git and must be supplied separately before building.

## Getting started

1. Open `OmniLibrary.xcodeproj` in Xcode and run the app on an iOS simulator. For a physical device, configure your Apple development team and a unique bundle identifier.
2. Tap **Website Sources** in the upper-left corner. Tap **+** to add a source, or tap the edit button beside an existing source. Tap a source to select it; swipe left to delete one. At least one source must remain.
3. Enter the required shared domain such as `https://example.com`; list, search, and Page URLs can then use relative paths such as `/novel/list`. Absolute URLs remain supported. Enter the list URL and CSS selectors. Add named Pages with their own list URLs to offer different categories or sort orders; they share the source’s list selectors. For list and chapter links, `this` uses the item element's own `href`; other selectors are evaluated within each item. A search URL can contain `{keyword}`. Leave it empty if the source does not support search. Search uses the source search URL independently of the selected Page.
4. Optionally configure detail-page selectors for the title, cover, author, and description. Configure the chapter item, title, and link selectors, then the text paragraph or image selector for the reading page. Reading-page selectors apply to the whole document. Images use the element's `currentSrc` or `src`.
5. If a website requires sign-in, tap **Sign In** in the upper-right corner and sign in or complete its verification in the built-in browser. Return to the app and reload. WebKit manages the website session.

## Site rule import

The **+** menu under **Website Sources** can import a limited subset of site rule JSON: a single site with CSS selectors, plain text, direct `href` and `src` attributes, and list, chapter, and image-page rules. Imported rules are converted to Omni Library's format; review the fields before saving.

Regular expressions, replacements, URL ID templates, pagination, multiple pages, JSONPath, function chains, and other advanced features are not supported. The importer rejects unsupported settings it recognizes.

## Page cache

Visited lists, book details and chapter text are cached on the device and reused on later visits. Pull down at the top of a list, detail, chapter directory or reading page to refresh that page. A refresh keeps existing cached content if the request fails. Cache entries are specific to the source rule and URL, and iOS may remove them when storage is needed. Images are not downloaded for offline use. Website Reader relies on WebKit and the website’s cache policies rather than the parsed-page cache. Website sessions are managed separately by WebKit. Cached content is not isolated by website account; sign out or account changes do not automatically clear it.

List URL, search URL, and list selectors are grouped under `indexRule`. Detail-page metadata and chapter-list selectors are grouped under `detailRule` in the JSON. Existing flat selector fields are migrated automatically.

## Current limitations

- Native reading currently follows a list → detail → chapter directory → chapter flow. News and other sites without chapter directories can be opened in the built-in browser but do not yet have a native reading flow.
- Rule editing requires knowledge of the site's HTML and CSS selectors. The site must provide selectable HTML; delayed loading, pagination, verification, special image loading, or access restrictions may require additional work.
- Offline downloads, favorites, reading progress, rule export, and Omni Library JSON import are not yet available.
- End-to-end testing on live websites and physical devices has not been completed.

## Project structure and rule storage

- `App`: app entry point.
- `Models`: data models.
- `Services`: web loading, parsing, and rule storage.
- `Views`: app screens.
- `Resources/DefaultRules.json`: local initial rules, excluded from Git and required to build.

At runtime, rules are saved to `Application Support/rules.json` in the app sandbox. Changes made in the app update this file, not the bundled defaults. App updates do not automatically overwrite existing user rules. Rules saved by earlier versions in UserDefaults are migrated on first launch and removed from UserDefaults only after the new file is written successfully.
