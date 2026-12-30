# Workfreak web

The landing page at workfreak.me. Next.js, one static page in five languages, with no backend of its own.

The email form posts to the server in `server/`. Set `NEXT_PUBLIC_SERVER_URL` to its address, for example in `.env.local`. Without it the page shows no form.

## Languages

Serbian is at `/`, the others at `/en`, `/de`, `/es` and `/fr`, the same languages as the iPhone app. The texts are in `app/i18n`. `sr.ts` is the source: when you change a text there, change it in the other four files too. The build fails if a language misses a text, but it cannot tell that a translation is out of date.

The home page `/` opens in the visitor's language. It uses the language picked in the header, which a cookie remembers for a year, then the browser's language. Croatian, Bosnian and Montenegrin open in Serbian, other unsupported languages in English. Without a browser language, as with search engines, it stays in Serbian. An address with a language, such as `/de`, always opens in that language.

## Search engines and AI tools

`app/sitemap.ts` lists every page in every language, and `AppData.tsx` describes the app as schema.org data on the home page. `app/llms.txt/route.ts` is a short English summary for AI tools. Change it when the app gains or loses something.

In Vercel's firewall, keep Bot Protection on Log. On Challenge it also blocks AI tools that open a page for someone. A rate limit per IP address protects the site instead.

## Privacy policy and terms

The policy is at `/privacy`, and at `/en/privacy` and so on for the other languages. The terms of use are at `/terms`. The texts are in `app/i18n/privacy` and `app/i18n/terms`. `app/legal.ts` holds the name of the person or company responsible for the data, the date of the last change and the support address. A production build on Vercel fails while the name is empty.

Change the policy whenever the app sends something new to the assistant (`AssistantStore.swift`), the server's retention periods change (`server/src/db.js`) or a new company handles the data.

`next.config.ts` sets the security headers. The browser may only connect to this site and `NEXT_PUBLIC_SERVER_URL`, so add any new outside service there.

## Moving an API key to the phone

`/key` turns an Anthropic or OpenAI API key into a QR code, and the iPhone app scans it. The browser draws the code. The page has its own rules in `next.config.ts`, which stop the browser from sending anything, even to this site. Keep it that way: no outside scripts, no form around the field and no `name` on it, so the key can't end up in an address.

The code holds `workfreak-key:1:<company>:<key>`, where the company is `anthropic` or `openai`. `KeyScanner.swift` in the app reads the same format, so change both together.

The "Connect your own AI" section on the home page (`Connect.tsx`) explains this and the agent connection from [`mcp`](../../mcp/README.md). Its steps name buttons in the iPhone app, so change them together with the app and use the app's own translations. The QR codes in its pictures are samples that open the home page.

## Adding a language

Add it to `app/i18n/langs.ts`, `app/i18n/index.ts`, `app/i18n/privacy`, `app/i18n/terms` and `app/components/format.ts`, and add its share image to `public/og`. Use the app's own translations in `apps/ios/Common/Lang` for exercise names and other terms.

The page follows one day: the times above the sections match the list under "One day with Workfreak" (`moments` in `app/[lang]/page.tsx`). The demos run in the browser on made-up numbers and never call the assistant. They share one day, so keep the numbers the same everywhere: 1,030 of 2,200 kcal eaten, a free slot at 17:30 and 2 of 11 sets done. `HeroStage.tsx` plays the assistant scene once when the phone is on screen, never with Reduce Motion, and its opening copies `ContentView.swift`. `stars.ts` reads the GitHub star count on the server once an hour and shows it from 10 stars. `WatchDemo.tsx` and `WidgetDemo.tsx` draw the real screens from `apps/ios/WorkfreakWatch` and `apps/ios/WorkfreakWidget`, so change them together. `WeekDemo.tsx` copies `WeekCard.swift` without the weight and uses the app's own sentences, so change them together too. `--u` in `globals.css` is the size of one point on the device. Colors, icons and exercise figures match the iPhone app: colors live in `app/globals.css` and `Theme.swift`, figures in `app/components/figures.ts` and `FigureData.swift`. Advertise only what the iPhone app already does.

The story section describes the first web app and its two awards. The places come from the [Product Hunt leaderboard](https://www.producthunt.com/leaderboard/daily/2026/2/1/all) and the [BuiltByMe page](https://builtbyme.io/products/workfreak). The pictures in `public/v1` are its launch slides, with made-up data. The logos in `public/logos` are theirs, unchanged. The page links to both sites and loads nothing from them.

## When the app is on the App Store

Set `NEXT_PUBLIC_APP_STORE_URL` to its App Store address and redeploy. The page then shows the App Store badge and the QR code in place of the email form. Apple's badge must stay unmodified.

The QR code, `public/app-qr.svg`, points to `workfreak.me/app`. That address opens the home page now and redirects to the App Store once the variable is set, so a printed code keeps working.

## Run

```bash
npm ci
npm run dev      # http://localhost:3000
npm run lint
npm run build
```

Keep `public/sw.js` and `public/sw-push.js`. Browsers that installed the first Workfreak web app still ask for them, and `sw.js` clears the old cached app.
