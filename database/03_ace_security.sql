/* Grant database access to the accounts used by ACE and for manual testing.
   ACE integration node services run as LocalSystem on this machine.
   Rerun-safe. Requires sysadmin to execute. */

SET NOCOUNT ON;
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'NT AUTHORITY\SYSTEM')
    CREATE USER [NT AUTHORITY\SYSTEM] FOR LOGIN [NT AUTHORITY\SYSTEM];
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.database_role_members rm
    JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
    JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
    WHERE r.name = 'db_datareader' AND m.name = N'NT AUTHORITY\SYSTEM')
    ALTER ROLE db_datareader ADD MEMBER [NT AUTHORITY\SYSTEM];
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.database_role_members rm
    JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
    JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
    WHERE r.name = 'db_datawriter' AND m.name = N'NT AUTHORITY\SYSTEM')
    ALTER ROLE db_datawriter ADD MEMBER [NT AUTHORITY\SYSTEM];
GO

IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = N'ace_user')
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM sys.database_role_members rm
        JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
        JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
        WHERE r.name = 'db_datareader' AND m.name = N'ace_user')
        ALTER ROLE db_datareader ADD MEMBER [ace_user];

    IF NOT EXISTS (
        SELECT 1 FROM sys.database_role_members rm
        JOIN sys.database_principals r ON r.principal_id = rm.role_principal_id
        JOIN sys.database_principals m ON m.principal_id = rm.member_principal_id
        WHERE r.name = 'db_datawriter' AND m.name = N'ace_user')
        ALTER ROLE db_datawriter ADD MEMBER [ace_user];
END
GO

PRINT 'ACE database principals ready';
GO
