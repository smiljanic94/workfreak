# Deploying

## Server

Any host works if it can run a container and give you a Postgres address.

1. Build from the `server` folder. The `Dockerfile` there is all the host needs.
2. Set `DATABASE_URL`, `ANTHROPIC_API_KEY` and `ADMIN_SECRET` (at least 24 characters).
3. Set `DATABASE_SSL`:
   - `disable` for a private network without SSL
   - `verify` when the database has a publicly trusted certificate
   - `require` for SSL with a self-signed certificate, which is encrypted but not verified
   - empty to let the server guess from the address
4. Set `TRUST_PROXY` to the number of proxies the host puts in front of the server. With 0, everyone behind the proxy shares one limit of ten wrong invite codes and ten email signups an hour. With a number that is too high, callers can fake their address and avoid the limit.
5. Point the health check at `/health`. The server listens on `PORT`, 8080 by default.
6. Run one instance.

The server creates its own tables on first start.

Use your own domain, such as `api.example.com`, as `SERVER_HOST` in the iPhone app. You can then change hosts by changing DNS, without a new app build.

### Railway

Railway stops reading `railway.json` on January 1, 2027, and new services can't use it, so this repo has none. Set these in the service settings instead:

| Setting | Value |
| --- | --- |
| Root directory | `/server` |
| Watch paths | `/server/**` |
| Health check path | `/health` |
| Restart policy | On failure |

For the variables, `DATABASE_URL` is `${{Postgres.DATABASE_URL}}`. Leave `DATABASE_SSL` empty and set `TRUST_PROXY` to 2. Railway sends the caller's address followed by its own proxy's, measured on December 25, 2026.

Details: [monorepos](https://docs.railway.com/guides/monorepo), [build settings](https://docs.railway.com/builds/build-configuration), [replacement for railway.json](https://docs.railway.com/infrastructure-as-code).

## Web

On Vercel, connect this repo and set the project's root directory to `apps/web`. Set `NEXT_PUBLIC_SERVER_URL` to the server's address, such as `https://api.example.com`. The email form posts there from the visitor's browser, so the address is public. The value is read at build time: redeploy after changing it. Without it the page builds without the form. Another Node host needs `npm ci`, `npm run build` and `npm start` in that folder.

## iPhone

Set `SERVER_HOST` and `DEVELOPMENT_TEAM` in `apps/ios/Local.xcconfig`, then archive in Xcode.
