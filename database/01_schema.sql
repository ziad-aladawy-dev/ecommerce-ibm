/* Enterprise Order & Payment Orchestration Hub - schema
   Target: Microsoft SQL Server, database AceAppDB, schema dbo.
   Safe to rerun: every object is guarded. */

SET NOCOUNT ON;
GO

IF OBJECT_ID('dbo.Orders', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Orders (
        OrderId        NVARCHAR(40)  NOT NULL CONSTRAINT PK_Orders PRIMARY KEY,
        CustomerId     NVARCHAR(40)  NOT NULL,
        CustomerName   NVARCHAR(200) NOT NULL,
        CustomerEmail  NVARCHAR(200) NULL,
        Tier           NVARCHAR(20)  NOT NULL CONSTRAINT DF_Orders_Tier DEFAULT ('STANDARD'),
        Status         NVARCHAR(30)  NOT NULL CONSTRAINT DF_Orders_Status DEFAULT ('RECEIVED'),
        Currency       NVARCHAR(3)   NOT NULL CONSTRAINT DF_Orders_Currency DEFAULT ('USD'),
        Subtotal       DECIMAL(18,2) NOT NULL CONSTRAINT DF_Orders_Subtotal DEFAULT (0),
        Tax            DECIMAL(18,2) NOT NULL CONSTRAINT DF_Orders_Tax DEFAULT (0),
        Total          DECIMAL(18,2) NOT NULL CONSTRAINT DF_Orders_Total DEFAULT (0),
        FraudScore     INT           NOT NULL CONSTRAINT DF_Orders_Fraud DEFAULT (0),
        IsExpress      BIT           NOT NULL CONSTRAINT DF_Orders_Express DEFAULT (0),
        CorrelationId  NVARCHAR(80)  NULL,
        CreatedAt      DATETIME2(3)  NOT NULL CONSTRAINT DF_Orders_Created DEFAULT (SYSUTCDATETIME()),
        UpdatedAt      DATETIME2(3)  NOT NULL CONSTRAINT DF_Orders_Updated DEFAULT (SYSUTCDATETIME())
    );
END;
GO

IF OBJECT_ID('dbo.OrderItems', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.OrderItems (
        ItemId        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_OrderItems PRIMARY KEY,
        OrderId       NVARCHAR(40)  NOT NULL,
        Sku           NVARCHAR(60)  NOT NULL,
        ProductName   NVARCHAR(200) NOT NULL,
        Quantity      INT           NOT NULL CONSTRAINT DF_OrderItems_Qty DEFAULT (1),
        UnitPrice     DECIMAL(18,2) NOT NULL CONSTRAINT DF_OrderItems_Price DEFAULT (0),
        LineTotal     DECIMAL(18,2) NOT NULL CONSTRAINT DF_OrderItems_Total DEFAULT (0),
        CONSTRAINT FK_OrderItems_Orders FOREIGN KEY (OrderId)
            REFERENCES dbo.Orders (OrderId) ON DELETE CASCADE
    );
END;
GO

IF OBJECT_ID('dbo.AuditLogs', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.AuditLogs (
        AuditId        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AuditLogs PRIMARY KEY,
        CorrelationId  NVARCHAR(80)  NOT NULL,
        FlowName       NVARCHAR(120) NOT NULL,
        Action         NVARCHAR(80)  NOT NULL,
        PayloadSummary NVARCHAR(1000) NULL,
        Status         NVARCHAR(30)  NOT NULL,
        CreatedAt      DATETIME2(3)  NOT NULL CONSTRAINT DF_AuditLogs_Created DEFAULT (SYSUTCDATETIME())
    );
END;
GO

IF OBJECT_ID('dbo.ErrorLogs', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.ErrorLogs (
        ErrorId       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ErrorLogs PRIMARY KEY,
        CorrelationId NVARCHAR(80)  NOT NULL,
        ErrorCode     NVARCHAR(40)  NOT NULL,
        Message       NVARCHAR(1000) NOT NULL,
        Severity      NVARCHAR(20)  NOT NULL,
        FailedNode    NVARCHAR(120) NULL,
        HttpStatus    INT           NOT NULL,
        CreatedAt     DATETIME2(3)  NOT NULL CONSTRAINT DF_ErrorLogs_Created DEFAULT (SYSUTCDATETIME())
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Orders_Status' AND object_id = OBJECT_ID('dbo.Orders'))
    CREATE INDEX IX_Orders_Status ON dbo.Orders (Status) INCLUDE (Tier, Total, CreatedAt);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Orders_CreatedAt' AND object_id = OBJECT_ID('dbo.Orders'))
    CREATE INDEX IX_Orders_CreatedAt ON dbo.Orders (CreatedAt DESC);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_AuditLogs_CreatedAt' AND object_id = OBJECT_ID('dbo.AuditLogs'))
    CREATE INDEX IX_AuditLogs_CreatedAt ON dbo.AuditLogs (CreatedAt DESC);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_ErrorLogs_CreatedAt' AND object_id = OBJECT_ID('dbo.ErrorLogs'))
    CREATE INDEX IX_ErrorLogs_CreatedAt ON dbo.ErrorLogs (CreatedAt DESC);
GO

PRINT 'Schema ready: Orders, OrderItems, AuditLogs, ErrorLogs';
GO
