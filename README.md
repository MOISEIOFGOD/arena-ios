# Arena iOS — WebView-обёртка для iPhone

Приложение на SwiftUI + WKWebView для https://arena.ai. Собирается в неподписанный `Arena.ipa` на GitHub Actions — **всё можно делать прямо с iPhone в Safari**.

## Всего 3 файла в репозитории

```
.github/workflows/build.yml   →  сборка и загрузка артефакта
project.yml                   →  настройки приложения + Info.plist
Arena/ArenaApp.swift          →  весь код Swift (точка входа, UI, WKWebView)
```

## Что реализовано

- Только iPhone (`TARGETED_DEVICE_FAMILY: 1`, iOS 16+).
- `WKWebsiteDataStore.default()` — постоянные cookies, токены и сессии.
- User-Agent мобильного Safari (`Version/... Mobile/15E148 Safari/604.1`).
- Свайпы назад/вперёд (`allowsBackForwardNavigationGestures = true`).
- Pull-to-refresh (`UIRefreshControl`).
- Полный экран без рамок: `.ignoresSafeArea(edges: .all)` + `contentInsetAdjustmentBehavior = .automatic` (корректные отступы под Dynamic Island и home indicator).
- Обработка `window.open()`, JS-диалогов и OAuth-редиректов.

## Как собрать с iPhone

1. GitHub → **+ → New repository** (пустой, без галочки Add a README file) → **Create repository**.
2. **Add file → Create new file**, в поле имени впишите точный путь и вставьте содержимое (повторить 3 раза):
   - `project.yml`
   - `.github/workflows/build.yml`
   - `Arena/ArenaApp.swift`
   → **Commit new file** каждый раз. В `project.yml` замените `com.yourname.arena` на свой Bundle ID.
3. **Actions → Build Arena.ipa → Run workflow** → дождитесь галочки → внизу страницы **Artifacts → Arena-ipa** → скачать ZIP, распаковать в «Файлы» → получить `Arena.ipa` и подписать через AltStore / TrollStore / SideStore (или передать на ПК для Sideloadly).
