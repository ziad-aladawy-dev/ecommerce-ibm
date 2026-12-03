# ODBC setup

Target: 64-bit system DSN `ACEHUBDB` on `localhost,1433`, database `AceAppDB`.
The ACE integration node runs as `LocalSystem`, so the DSN uses Windows integrated authentication.

## 1. Create the DSN

Run in an elevated PowerShell or Command Prompt:

```bat
odbcconf configsysdsn "ODBC Driver 17 for SQL Server" "DSN=ACEHUBDB;SERVER=localhost,1433;DATABASE=AceAppDB;Trusted_Connection=Yes;Encrypt=Yes;TrustServerCertificate=Yes"
```

Verify:

```bat
reg query "HKLM\Software\ODBC\ODBC.INI\ACEHUBDB"
```

## 2. Grant database access

The Windows login `NT AUTHORITY\SYSTEM` must exist as a database user with read/write rights.
Run `03_ace_security.sql` as a sysadmin.

## 3. Test

```bat
sqlcmd -D -S ACEHUBDB -Q "SELECT DB_NAME() AS db, SUSER_SNAME() AS login;"
```

If `sqlcmd` does not support `-D` on your build, use:

```bat
sqlcmd -S localhost,1433 -E -d AceAppDB -Q "SELECT DB_NAME() AS db, SUSER_SNAME() AS login;"
```

## Fallback

If Windows integrated authentication is not acceptable, create the DSN with SQL authentication instead:

```bat
odbcconf configsysdsn "ODBC Driver 17 for SQL Server" "DSN=ACEHUBDB;SERVER=localhost,1433;DATABASE=AceAppDB;UID=ace_user;PWD=<password>;Encrypt=Yes;TrustServerCertificate=Yes"
```

The password is then stored in the DSN. The project itself never contains it.
