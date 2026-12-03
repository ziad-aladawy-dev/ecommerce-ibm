# ACE Workspace

ACE Toolkit-compatible source for the three deployable artifacts.

| Directory | Artifact | Purpose |
| --- | --- | --- |
| `Common_SharedLib/` | `Common_SharedLib` | Error handler subflow, audit logger subflow, shared ESQL utilities, DFDL schema. |
| `FulfillmentEngine_App/` | `FulfillmentEngine_App` | Callable flows: pricing/fraud scoring and inventory reservation. |
| `OrderHub_API/` | `OrderHub_API` | REST API project, `OrderHub-swagger.json`, MQ consumer and async inventory response flows. |

The REST API root contains `restapi.descriptor`, not `application.descriptor`. Shared library references are declared inside the REST descriptor. Generated operation routing lives in `OrderHub_API/gen/OrderHub_API.msgflow`.

Do not place generated BAR files or runtime work directories here. The packaging script writes BAR files to ignored `../build/`; the independent server work directory is ignored `../ace-runtime/HUBServer/`.
