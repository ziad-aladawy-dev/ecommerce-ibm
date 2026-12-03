/* Demo seed data. Idempotent: existing OrderId values are left untouched. */

SET NOCOUNT ON;
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Orders WHERE OrderId = 'ORD-10001')
    INSERT INTO dbo.Orders (OrderId, CustomerId, CustomerName, CustomerEmail, Tier, Status, Currency, Subtotal, Tax, Total, FraudScore, IsExpress, CorrelationId)
    VALUES ('ORD-10001', 'CUST-501', 'Mona Ali', 'mona@example.com', 'VIP', 'RECEIVED', 'USD', 1200.00, 180.00, 1380.00, 15, 1, 'seed-10001');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.Orders WHERE OrderId = 'ORD-10002')
    INSERT INTO dbo.Orders (OrderId, CustomerId, CustomerName, CustomerEmail, Tier, Status, Currency, Subtotal, Tax, Total, FraudScore, IsExpress, CorrelationId)
    VALUES ('ORD-10002', 'CUST-502', 'Omar Hassan', 'omar@example.com', 'STANDARD', 'PROCESSING', 'USD', 240.00, 36.00, 276.00, 10, 0, 'seed-10002');
GO

IF NOT EXISTS (SELECT 1 FROM dbo.OrderItems WHERE OrderId = 'ORD-10001' AND Sku = 'SKU-LAPTOP-14')
    INSERT INTO dbo.OrderItems (OrderId, Sku, ProductName, Quantity, UnitPrice, LineTotal)
    VALUES ('ORD-10001', 'SKU-LAPTOP-14', '14 inch business laptop', 1, 1200.00, 1200.00);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.OrderItems WHERE OrderId = 'ORD-10002' AND Sku = 'SKU-DOCK-01')
    INSERT INTO dbo.OrderItems (OrderId, Sku, ProductName, Quantity, UnitPrice, LineTotal)
    VALUES ('ORD-10002', 'SKU-DOCK-01', 'USB-C docking station', 2, 120.00, 240.00);
GO

IF NOT EXISTS (SELECT 1 FROM dbo.AuditLogs WHERE CorrelationId = 'seed-10001')
    INSERT INTO dbo.AuditLogs (CorrelationId, FlowName, Action, PayloadSummary, Status)
    VALUES ('seed-10001', 'SeedScript', 'SEED_ORDER', 'Seeded VIP demo order', 'OK');
GO

PRINT 'Seed data ready';
GO
