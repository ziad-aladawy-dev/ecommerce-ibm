# Phase 1 — Environment Discovery and Project Architecture

Date: 2026-11-30
Host: HELIOS-300P
Working root: `D:\home\Projects\IBM_ACE_Grad`

## 1. Operating System and Tooling

| Item | Finding |
| --- | --- |
| OS | Windows, kernel `10.0.26300.9974` |
| Shell available | Git Bash, PowerShell via Windows |
| Git | `2.55.0.windows.1` |
| curl | `8.21.0` |
| Node.js | `v24.18.0` |
| npm | `11.16.0` |
| Angular CLI | Not installed globally. Latest `@angular/cli` is `22.3.0`, which requires Node `^24.15.0`; installed Node satisfies that. |
| Java | Temurin OpenJDK `11.0.32.1` |
| Free disk on `D:` | 136 GB |

Angular will be scaffolded with `npx @angular/cli@22.3.0` or after a global install. No global CLI exists yet.

## 2. IBM App Connect Enterprise v12

| Item | Finding |
| --- | --- |
| Install path | `C:\Program Files\IBM\ACE\12.0.3.0` |
| Profile script | `C:\Program Files\IBM\ACE\12.0.3.0\server\bin\mqsiprofile.cmd` |
| `ibmint` | Present at `server\bin\ibmint.exe`; works after the profile is loaded |
| `mqsilist` | Present at `server\bin\mqsilist.exe`; works after the profile is loaded |
| Toolkit | Installed under `tools\` (`eclipse.exe`, `IIBToolsLauncher.exe`) |
| Work directory | `C:\ProgramData\IBM\MQSI` |

Integration nodes:

| Node | State | Details |
| --- | --- | --- |
| `APINode` | Running | Integration server `APIServer`; HTTP listener on port `7800`; administration endpoint `http://HELIOS-300P:4416` |
| `DbConnectNode` | Stopped | Server `DbConnectServer` |
| `PlaygroundNode` | Stopped | Servers `ECommerceServer`, `Lab`, `Loops` |

The running `APIServer` already hosts `SimpleAPI` and `DBConnectApplication`. `SimpleAPI` performs customer CRUD against the `Customers` table using DSN `ACEAPPDB`.

`7800` is therefore occupied. `7600`, `7801`, and `7802` are free.

## 3. Database

| Item | Finding |
| --- | --- |
| Engine | Microsoft SQL Server 2022 Express, `15.0.2000.5`, 64-bit |
| Instance | Default instance `MSSQLSERVER` on `localhost,1433` |
| Database | `AceAppDB` exists |
| Existing tables | `Customers` only |
| System DSN | `ACEAPPDB`, driver `ODBC Driver 17 for SQL Server` |
| DSN target | `localhost,1433`, `Encrypt=Yes`, `TrustServerCertificate=Yes`, `Trusted_Connection=No`, `LastUser=ace_user` |
| Current Windows login | `HELIOS-300P\dev`, member of `sysadmin` |
| SQL login `ace_user` | Exists, but its password is not stored in the DSN or in project files |
| `sqlcmd` | Available at `C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\170\Tools\Binn\sqlcmd` |

The Windows login can administer the instance and can read/write `AceAppDB`. A SQL-auth test for `ace_user` failed because no password is available.

## 4. IBM MQ

| Item | Finding |
| --- | --- |
| Version | IBM MQ `9.2.4.0` |
| Queue manager | `Playground`, running |
| Listener | `LISTENER.TCP`, running; port `1414` is listening |
| Existing non-system queues | Only `AMQ.MQEXPLORER.*`; no project queues yet |
| Binaries on PATH | `dspmq`, `strmqm`, `runmqsc` at `C:\Program Files\IBM\MQ\bin64` |

Bindings mode is available locally because ACE and MQ run on the same host. The project queues will be created in a later phase.

## 5. Monorepo Layout Created

```
D:\home\Projects\IBM_ACE_Grad
├── ace-workspace\
│   ├── Common_SharedLib\
│   ├── FulfillmentEngine_App\
│   └── OrderHub_API\
├── database\
├── mq\
├── scripts\
├── angular-frontend\
└── docs\
```

Each directory contains a short `README.md` describing its planned contents. No ACE flows, ESQL, DDL, or Angular code were generated in this phase.

## 6. Decisions and Blockers for Phase 2/3

### 6.1 HTTP port conflict

`APIServer` under the running `APINode` already owns `7800`. Options:

- **A. Dedicated integration server on `7801` (recommended).** Create a new integration server for `OrderHub_API`, leave the existing `APINode`/`APIServer` untouched, and set the Angular proxy to `http://localhost:7801`. The spec permits a configurable ACE base URL in the UI.
- **B. Reuse the existing `APIServer` on `7800`.** Deploy the new applications into `APIServer`. No port change, but our apps would share a runtime with the existing `SimpleAPI` and `DBConnectApplication`.
- **C. Stop `APINode` and reuse `7800` for a new dedicated runtime.** Matches the spec's default port exactly, but stops existing ACE applications.

### 6.2 Database credentials

The DSN points at `ace_user` but has no stored password. Options:

- **A. Create a dedicated SQL login (recommended).** Create `acehub_user` with a generated password, grant `db_owner` on `AceAppDB`, and create system DSN `ACEHUBDB` using that login. This avoids changing the existing `ace_user` login. The password will be kept in a locally generated, git-ignored `.env.local` file and referenced by scripts; it will not be written into ESQL or committed files.
- **B. Use the existing `ace_user` login.** Requires the current password from you.
- **C. Use Windows integrated authentication.** Requires the ACE service account to have SQL Server access; the ACE node runs as a service, so this needs extra configuration.

### 6.3 Angular tooling

No global Angular CLI. Recommended: `npx @angular/cli@22.3.0 new angular-frontend --standalone --routing --style=scss` in Phase 4, or install `@angular/cli@22.3.0` globally first.

## 7. Verification Commands Used

```bat
call "C:\Program Files\IBM\ACE\12.0.3.0\server\bin\mqsiprofile.cmd"
mqsilist
ibmint --version
dspmq
runmqsc Playground
sqlcmd -S localhost,1433 -E -Q "SELECT name FROM sys.databases;"
```

All checks above completed without errors. ACE, MQ, SQL Server, Node.js, and the ACE Toolkit are present and usable.
