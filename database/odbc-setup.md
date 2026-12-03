# ACEHUBDB ODBC connection

The local deployment uses an **interactive independent IntegrationServer** and a **64-bit user-scope DSN** named `ACEHUBDB`, pointing to SQL Server `localhost,1433`, database `AceAppDB`. It uses Windows integrated authentication. Run the server as the same user who creates this DSN; a service running as `LocalSystem` cannot see the user's DSN.

In PowerShell under that user:

```powershell
Add-OdbcDsn -Name ACEHUBDB -DriverName 'ODBC Driver 17 for SQL Server' -Platform '64-bit' -DsnType User -SetPropertyValue @(
  'SERVER=localhost,1433',
  'DATABASE=AceAppDB',
  'Trusted_Connection=Yes',
  'Encrypt=Yes',
  'TrustServerCertificate=Yes'
)
Get-OdbcDsn -Name ACEHUBDB
```

Verify database access with:

```powershell
sqlcmd -S localhost,1433 -E -d AceAppDB -Q 'SELECT DB_NAME() AS DatabaseName, SUSER_SNAME() AS LoginName'
```

Grant that Windows login `db_datareader` and `db_datawriter` in `AceAppDB`; [03_ace_security.sql](03_ace_security.sql) also configures the optional `ace_user` and `LocalSystem` principals if applicable. Never put SQL credentials in the repository. If switching to SQL authentication, configure the DSN and ACE credentials outside version control and restart the integration server.

## Managed `OrderHubNode/HUBServer`

The managed node runs as `LocalSystem`, not the interactive user. From an **elevated** PowerShell run `.\scripts\setup-managed-node.ps1` at the repository root. It creates a separate **system-scope** 64-bit `ACEHUBDB` DSN with the same SQL Server connection details, then creates the managed node. The existing user DSN and independent server are left intact. Verify `NT AUTHORITY\SYSTEM` has read/write access in `AceAppDB` using `03_ace_security.sql`; SQL access for the interactive user alone does not grant service access.
