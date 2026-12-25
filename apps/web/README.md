# Workfreak web

A placeholder page for workfreak.me while the new web app is being built. Next.js, with no backend and no settings.

```bash
npm ci
npm run dev      # http://localhost:3000
npm run lint
npm run build
```

Keep `public/sw.js` and `public/sw-push.js`. Browsers that installed the first Workfreak web app still ask for them, and `sw.js` clears the old cached app.

The first web app is in the private repo `smiljanic94/workfreak.me`, on the branch `archive/workfreak-v1`.
