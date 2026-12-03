# ACE Workspace

ACE Toolkit-compatible source for the three deployable artifacts.

| Directory | Artifact | Purpose |
| --- | --- | --- |
| `Common_SharedLib/` | `Common_SharedLib` | Error handler subflow, audit logger subflow, shared ESQL utilities, DFDL schema. |
| `FulfillmentEngine_App/` | `FulfillmentEngine_App` | Callable flows: pricing/fraud scoring and inventory reservation. |
| `OrderHub_API/` | `OrderHub_API` | REST API application, `swagger.json`, MQ consumer flow. |

Expected project files: `.project`, `.settings`, `.msgflow`, `.subflow`, `.esql`, `swagger.json`, DFDL schemas.

Do not place generated BAR files or runtime work directories here. Build output goes to `../scripts/` staging or a temp directory.
