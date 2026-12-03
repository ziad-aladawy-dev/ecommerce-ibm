# Scripts

Planned contents:
- `env.ps1` or `env.cmd` — loads `mqsiprofile.cmd` and shared variables.
- `build.ps1` — packages the three projects with `ibmint package`.
- `deploy.ps1` — applies BAR overrides and deploys with `ibmint deploy`.
- `start-server.ps1` — creates/starts the local integration server and verifies startup.
- `smoke-test.ps1` — calls every REST endpoint and checks status codes.

Do not store credentials in these files. Read them from environment variables or a local ignored file.
