# IBM MQ queues

There are **two separate queue managers**. The working independent ACE server still uses `Playground`; the dedicated managed `OrderHubNode/HUBServer` uses `OrderHubQM`. Both own local queues named `ORDER.EVENTS.IN`, `ORDER.AUDIT.Q`, `ORDER.DLQ` plus alias `ORDER.EVENTS.ALIAS`; messages do **not** cross between managers.

Create and start `OrderHubQM` in an elevated PowerShell at the repository root:

```powershell
.\scripts\setup-orderhub-mq.ps1
dspmq
```

The script defines queues and dead-letter routing from [OrderHubQM.mqsc](OrderHubQM.mqsc) without `REPLACE` and never changes the default queue manager. For a partially completed run, inspect existing MQ objects and use `-ReuseExistingQueueManager` to create only missing queues. In **IBM MQ Explorer → Queue Managers → OrderHubQM → Queues**, view queue properties and depths. No remote listener/channel is exposed; ACE connects locally. `ORDER_EVENTS.mqsc` is the earlier Playground definition; leave it and existing messages untouched.

`updateOrderStatus` publishes to its server's `ORDER.EVENTS.IN` with MQMD and MQRFH2 metadata. `OrderEventConsumer` reads that queue, logs a SQL audit row, and archives the event to `ORDER.AUDIT.Q`. `OrchestrationAsyncResponse` also archives successful inventory replies to `ORDER.AUDIT.Q`. The managed ACE `LocalSystem` account must have connect, input and output access to `OrderHubQM` and the three queues; check MQ authority logs if deployment cannot start an MQ flow.
