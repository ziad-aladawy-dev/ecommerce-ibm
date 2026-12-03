# SQL Server data store

Database `AceAppDB`, schema `dbo`, 64-bit ODBC DSN `ACEHUBDB`. The deployed independent server runs under the interactive user `dev`, who owns the user-scope DSN and has access through Windows integrated authentication. See [odbc-setup.md](odbc-setup.md) for reproduction.

Apply in order with a sufficiently privileged SQL Server login:

```powershell
sqlcmd -S localhost,1433 -E -d AceAppDB -i database\01_schema.sql
sqlcmd -S localhost,1433 -E -d AceAppDB -i database\02_seed.sql
sqlcmd -S localhost,1433 -E -d AceAppDB -i database\03_ace_security.sql
```

`01_schema.sql` creates `Orders`, `OrderItems`, `AuditLogs`, and `ErrorLogs`; `02_seed.sql` inserts demo records; `03_ace_security.sql` grants required table access to configured ACE principals. Scripts are guarded so reruns do not recreate existing objects.
