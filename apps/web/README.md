# Workfreak web

The landing page at workfreak.me. Next.js, one static page in Serbian, with no backend of its own.

The email form posts to the server in `server/`. Set `NEXT_PUBLIC_SERVER_URL` to its address, for example in `.env.local`. Without it the page shows no form.

The demos run in the browser on made-up numbers and never call the assistant. Colors, icons and exercise figures match the iPhone app: colors live in `app/globals.css` and `Theme.swift`, figures in `app/components/figures.ts` and `FigureData.swift`. Advertise only what the iPhone app already does.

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

The first web app is in the private repo `smiljanic94/workfreak.me`, on the branch `archive/workfreak-v1`.
