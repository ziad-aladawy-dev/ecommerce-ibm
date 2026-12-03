# Automation scripts

From the repository root in PowerShell:

```powershell
.\scripts\build-deploy.ps1
.\scripts\start-server.ps1
.\scripts\verify-server.ps1
.\scripts\smoke-test.ps1
```

`build-deploy.ps1` loads ACE's profile, initializes the independent server work directory when missing, copies `server.override.yaml` only when no local override exists, packages each artifact under ignored `build/`, and deploys library → callable application → REST API. It also removes a stale `OrderHub_API/application.descriptor` left behind by older deployments; REST APIs use only `restapi.descriptor`. Use `-SkipPackage` to skip BAR creation, `-WorkDirectory` and `-AceHome` to use other paths.

`start-server.ps1` runs the independent IntegrationServer in the current terminal. Its interactive Windows user must own the `ACEHUBDB` ODBC DSN and be authorized for SQL Server and MQ. Stop with Ctrl+C; restart after redeployment.

`verify-server.ps1` checks the current startup log for all five flows and zero BIP startup errors, then checks `/health`. `smoke-test.ps1` runs that verification first, checks 16 API cases at `http://localhost:7800/api/v1`, and creates uniquely named sample orders. Override its target with `-BaseUrl`.

The script files contain no passwords. Configure SQL authentication or integrated authentication outside version control.

For the Toolkit-visible managed hierarchy, see the **ACE Toolkit and managed Integration Node** section in `../README.md`. Run `open-toolkit.ps1` to launch a separate Toolkit workspace and import the three projects **without copying**. In elevated PowerShell, run `setup-orderhub-mq.ps1` first to create `OrderHubQM` and its queues, then `setup-managed-node.ps1` to create the dedicated `OrderHubNode/HUBServer` and system DSN. Run `deploy-managed.ps1` afterward; managed HTTP is `7801`. Neither script stops or redeploys the independent server on `7800` or its `Playground` queue manager.
