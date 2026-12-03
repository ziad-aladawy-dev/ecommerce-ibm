# ACE Integration Workbench

Standalone Angular 22.3.0 frontend with Signals, `HttpClient`, Reactive Forms, status monitoring, payload presets, form/raw editors, syntax-highlighted response inspection, and an auto-refreshing audit/error feed.

Run `npm ci` and `npm start`, then open `http://localhost:4200/`. The Angular development server proxies `/api` to ACE port 7800 via `proxy.conf.json`. The API BASE control can target a different ACE base URL. Start ACE first using `..\scripts\start-server.ps1` from the repository root.

Run `npm run build` for a production bundle and `npm test -- --watch=false` for component tests. See [the project guide](../README.md) for architecture, endpoint descriptions, and a presentation walkthrough.
