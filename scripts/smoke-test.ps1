param(
    [string]$BaseUrl = 'http://localhost:7800/api/v1',
    [switch]$ManagedNode
)

$ErrorActionPreference = 'Stop'
$BaseUrl = $BaseUrl.TrimEnd('/')
& (Join-Path $PSScriptRoot 'verify-server.ps1') -BaseUrl $BaseUrl -ManagedNode:$ManagedNode
$token = [guid]::NewGuid().ToString('N').Substring(0, 10)
$results = [System.Collections.Generic.List[string]]::new()

function Test-Endpoint {
    param(
        [string]$Name,
        [string]$Method,
        [string]$Path,
        [int]$ExpectedStatus,
        [string]$Body = '',
        [string]$ContentType = 'application/json'
    )
    $args = @{
        Uri = "$BaseUrl$Path"
        Method = $Method
        TimeoutSec = 20
        SkipHttpErrorCheck = $true
    }
    if ($Body) {
        $args.Body = $Body
        $args.ContentType = $ContentType
    }
    $response = Invoke-WebRequest @args
    if ($response.StatusCode -ne $ExpectedStatus) {
        throw "$Name expected HTTP $ExpectedStatus, got $($response.StatusCode): $($response.Content)"
    }
    $data = $null
    if ($response.Content) {
        $data = $response.Content | ConvertFrom-Json
    }
    $results.Add("$Name HTTP $($response.StatusCode)")
    return $data
}

$health = Test-Endpoint 'health' GET '/health' 200
if ($health.database -ne 'UP') { throw 'Health reports database unavailable' }
$null = Test-Endpoint 'list orders' GET '/orders?limit=5' 200
$null = Test-Endpoint 'filtered orders' GET '/orders?status=RECEIVED&tier=STANDARD&minAmount=0' 200
$null = Test-Endpoint 'missing order' GET "/orders/NOT-FOUND-$token" 404

$orderId = "SMOKE-$token"
$orderBody = @{
    orderId = $orderId
    customerId = "CUSTOMER-$token"
    customerName = 'Smoke Test'
    tier = 'VIP'
    items = @(@{ sku = 'SMOKE-SKU'; quantity = 2; unitPrice = 19.95 })
} | ConvertTo-Json -Compress -Depth 6
$created = Test-Endpoint 'create VIP order' POST '/orders' 201 $orderBody
if ($created.orderId -ne $orderId -or $created.route -ne 'VIP') {
    throw "Order routing failed: $($created | ConvertTo-Json -Compress)"
}
$detail = Test-Endpoint 'read order and items' GET "/orders/$orderId" 200
if ($detail.itemCount -ne 1) { throw 'Order item persistence failed' }

$statusBody = '{"status":"PROCESSING","comment":"Automated smoke test"}'
$status = Test-Endpoint 'publish MQ status event' PUT "/orders/$orderId/status" 200 $statusBody
if (-not $status.mqEventPublished) { throw 'Status event not published' }
$orchestrated = Test-Endpoint 'sync and async callable' POST "/orders/$orderId/orchestrate" 200 '{}'
if (-not $orchestrated.pricing.total -or $orchestrated.asyncReservation.status -ne 'PENDING') {
    throw 'Callable orchestration result incomplete'
}

$batch = "orderId,customerId,customerName,customerEmail,tier,currency,sku,productName,quantity,unitPrice`nB-$token,C-$token,Batch Customer,,STANDARD,USD,SKU-B,Batch Product,1,2.50"
$batchResult = Test-Endpoint 'CSV splitter' POST '/orders/batch' 200 $batch 'text/csv'
if ($batchResult.accepted -ne 1) { throw 'CSV child was not accepted' }
$xml = '<Order xmlns="http://hub.example.com/order" id="XML-' + $token + '"><Customer id="X"><Name>XML Customer</Name></Customer><Items><Item sku="SKU-X" quantity="2" unitPrice="4.50"/></Items></Order>'
$transformed = Test-Endpoint 'XMLNSC transformer' POST '/transform/xml-to-json' 200 $xml 'application/xml'
if ($transformed.lineCount -ne 1) { throw 'XML line transformation failed' }

$null = Test-Endpoint 'validation error' POST '/simulate/error' 400 '{"errorType":"VALIDATION_ERROR"}'
$null = Test-Endpoint 'business error' POST '/simulate/error' 422 '{"errorType":"BUSINESS_RULE_EXCEPTION"}'
$null = Test-Endpoint 'database error' POST '/simulate/error' 500 '{"errorType":"DB_FAILURE"}'
$null = Test-Endpoint 'unhandled error' POST '/simulate/error' 500 '{"errorType":"UNHANDLED_FAULT"}'

$audit = Test-Endpoint 'audit monitor' GET '/audit?limit=30' 200
$errors = Test-Endpoint 'error monitor' GET '/errors?limit=10' 200
if ($errors.count -lt 4) { throw 'Error handler did not persist all simulated failures' }

# The background consumer and async response may complete shortly after HTTP returns.
$observed = @($audit.entries | Where-Object { $_.flowName -eq 'OrderEventConsumer' -and $_.payloadSummary -like "*$orderId*" }).Count -gt 0
$async = @($audit.entries | Where-Object { $_.flowName -eq 'orchestrateOrder.async' -and $_.payloadSummary -like "*$orderId*" }).Count -gt 0
if (-not $observed -or -not $async) {
    Write-Warning 'Background MQ/async audit not yet visible; check GET /audit again after propagation completes.'
}
$results | ForEach-Object { Write-Host "PASS $_" }
Write-Host "Smoke test completed: $($results.Count) endpoints; sample order $orderId"
