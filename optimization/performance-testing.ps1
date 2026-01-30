# Power BI Performance Testing Script
# This script tests various performance metrics for Power BI reports and datasets

param(
    [Parameter(Mandatory=$true)]
    [string]$WorkspaceId,

    [Parameter(Mandatory=$true)]
    [string]$DatasetId,

    [Parameter(Mandatory=$false)]
    [string]$ReportId,

    [Parameter(Mandatory=$false)]
    [int]$Iterations = 10,

    [Parameter(Mandatory=$false)]
    [string]$OutputPath = ".\performance-results.json"
)

Import-Module MicrosoftPowerBIMgmt

Write-Host "Power BI Performance Testing Script" -ForegroundColor Cyan
Write-Host "====================================" -ForegroundColor Cyan
Write-Host ""

# Results collection
$testResults = @{
    TestDate = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    WorkspaceId = $WorkspaceId
    DatasetId = $DatasetId
    ReportId = $ReportId
    Tests = @()
}

#region Helper Functions

function Measure-QueryPerformance {
    param(
        [string]$WorkspaceId,
        [string]$DatasetId,
        [string]$Query
    )

    $startTime = Get-Date

    try {
        $body = @{
            queries = @(
                @{
                    query = $Query
                }
            )
        } | ConvertTo-Json -Depth 10

        $result = Invoke-PowerBIRestMethod `
            -Url "groups/$WorkspaceId/datasets/$DatasetId/executeQueries" `
            -Method Post `
            -Body $body

        $endTime = Get-Date
        $duration = ($endTime - $startTime).TotalMilliseconds

        return @{
            Success = $true
            Duration = $duration
            Result = $result
        }
    }
    catch {
        $endTime = Get-Date
        $duration = ($endTime - $startTime).TotalMilliseconds

        return @{
            Success = $false
            Duration = $duration
            Error = $_.Exception.Message
        }
    }
}

function Test-DatasetRefreshPerformance {
    param(
        [string]$WorkspaceId,
        [string]$DatasetId
    )

    Write-Host "Testing dataset refresh performance..." -ForegroundColor Yellow

    $startTime = Get-Date

    try {
        # Trigger refresh
        $url = "groups/$WorkspaceId/datasets/$DatasetId/refreshes"
        Invoke-PowerBIRestMethod -Url $url -Method Post -Body "{}"

        # Monitor refresh
        $timeout = (Get-Date).AddMinutes(60)
        $completed = $false
        $status = "Unknown"

        while ((Get-Date) -lt $timeout -and -not $completed) {
            Start-Sleep -Seconds 10

            $refreshUrl = "groups/$WorkspaceId/datasets/$DatasetId/refreshes?`$top=1"
            $refreshStatus = Invoke-PowerBIRestMethod -Url $refreshUrl -Method Get | ConvertFrom-Json

            $status = $refreshStatus.value[0].status

            if ($status -eq "Completed" -or $status -eq "Failed") {
                $completed = $true
            }
        }

        $endTime = Get-Date
        $duration = ($endTime - $startTime).TotalSeconds

        return @{
            Success = ($status -eq "Completed")
            Duration = $duration
            Status = $status
        }
    }
    catch {
        $endTime = Get-Date
        $duration = ($endTime - $startTime).TotalSeconds

        return @{
            Success = $false
            Duration = $duration
            Error = $_.Exception.Message
        }
    }
}

function Get-DatasetMetrics {
    param(
        [string]$WorkspaceId,
        [string]$DatasetId
    )

    try {
        # Get dataset info
        $datasetUrl = "groups/$WorkspaceId/datasets/$DatasetId"
        $dataset = Invoke-PowerBIRestMethod -Url $datasetUrl -Method Get | ConvertFrom-Json

        # Get refresh history
        $refreshUrl = "groups/$WorkspaceId/datasets/$DatasetId/refreshes?`$top=10"
        $refreshHistory = Invoke-PowerBIRestMethod -Url $refreshUrl -Method Get | ConvertFrom-Json

        # Calculate statistics
        $completedRefreshes = $refreshHistory.value | Where-Object { $_.status -eq "Completed" }
        $failedRefreshes = $refreshHistory.value | Where-Object { $_.status -eq "Failed" }

        $avgRefreshDuration = 0
        if ($completedRefreshes.Count -gt 0) {
            $durations = $completedRefreshes | ForEach-Object {
                if ($_.startTime -and $_.endTime) {
                    ([DateTime]$_.endTime - [DateTime]$_.startTime).TotalSeconds
                }
            } | Where-Object { $_ -ne $null }

            if ($durations.Count -gt 0) {
                $avgRefreshDuration = ($durations | Measure-Object -Average).Average
            }
        }

        return @{
            DatasetName = $dataset.name
            ConfiguredBy = $dataset.configuredBy
            TotalRefreshes = $refreshHistory.value.Count
            CompletedRefreshes = $completedRefreshes.Count
            FailedRefreshes = $failedRefreshes.Count
            SuccessRate = if ($refreshHistory.value.Count -gt 0) {
                [math]::Round(($completedRefreshes.Count / $refreshHistory.value.Count) * 100, 2)
            } else { 0 }
            AvgRefreshDuration = [math]::Round($avgRefreshDuration, 2)
        }
    }
    catch {
        Write-Warning "Failed to get dataset metrics: $_"
        return $null
    }
}

#endregion

#region Performance Tests

Write-Host "Test 1: Dataset Metrics Analysis" -ForegroundColor Green
Write-Host "=================================" -ForegroundColor Green

$metricsResult = Get-DatasetMetrics -WorkspaceId $WorkspaceId -DatasetId $DatasetId

if ($metricsResult) {
    Write-Host "Dataset: $($metricsResult.DatasetName)"
    Write-Host "Total Refreshes: $($metricsResult.TotalRefreshes)"
    Write-Host "Success Rate: $($metricsResult.SuccessRate)%"
    Write-Host "Average Refresh Duration: $($metricsResult.AvgRefreshDuration) seconds"
    Write-Host ""

    $testResults.Tests += @{
        TestName = "Dataset Metrics"
        Result = $metricsResult
    }
}

Write-Host "Test 2: DAX Query Performance" -ForegroundColor Green
Write-Host "==============================" -ForegroundColor Green

# Define test queries
$testQueries = @(
    @{
        Name = "Simple Aggregation"
        Query = "EVALUATE ROW(""Total"", COUNTROWS('FactSales'))"
    },
    @{
        Name = "Date Filtering"
        Query = "EVALUATE CALCULATETABLE('FactSales', 'DimDate'[Year] = 2023)"
    },
    @{
        Name = "Complex Calculation"
        Query = "EVALUATE ROW(""Result"", SUMX(ALL('FactSales'), [Total Sales]))"
    }
)

foreach ($testQuery in $testQueries) {
    Write-Host "Running: $($testQuery.Name)..."

    $queryResults = @()
    for ($i = 1; $i -le $Iterations; $i++) {
        $result = Measure-QueryPerformance `
            -WorkspaceId $WorkspaceId `
            -DatasetId $DatasetId `
            -Query $testQuery.Query

        $queryResults += $result
        Write-Progress -Activity "Testing $($testQuery.Name)" -Status "Iteration $i of $Iterations" -PercentComplete (($i / $Iterations) * 100)
    }

    $successfulQueries = $queryResults | Where-Object { $_.Success -eq $true }

    if ($successfulQueries.Count -gt 0) {
        $avgDuration = ($successfulQueries | Measure-Object -Property Duration -Average).Average
        $minDuration = ($successfulQueries | Measure-Object -Property Duration -Minimum).Minimum
        $maxDuration = ($successfulQueries | Measure-Object -Property Duration -Maximum).Maximum

        Write-Host "  Average: $([math]::Round($avgDuration, 2))ms" -ForegroundColor Cyan
        Write-Host "  Min: $([math]::Round($minDuration, 2))ms" -ForegroundColor Cyan
        Write-Host "  Max: $([math]::Round($maxDuration, 2))ms" -ForegroundColor Cyan
        Write-Host "  Success Rate: $([math]::Round(($successfulQueries.Count / $Iterations) * 100, 2))%" -ForegroundColor Cyan
        Write-Host ""

        $testResults.Tests += @{
            TestName = $testQuery.Name
            Iterations = $Iterations
            AvgDuration = [math]::Round($avgDuration, 2)
            MinDuration = [math]::Round($minDuration, 2)
            MaxDuration = [math]::Round($maxDuration, 2)
            SuccessRate = [math]::Round(($successfulQueries.Count / $Iterations) * 100, 2)
        }
    }
    else {
        Write-Host "  All queries failed" -ForegroundColor Red
        Write-Host ""
    }
}

Write-Host "Test 3: Refresh History Analysis" -ForegroundColor Green
Write-Host "=================================" -ForegroundColor Green

try {
    $refreshUrl = "groups/$WorkspaceId/datasets/$DatasetId/refreshes?`$top=50"
    $refreshHistory = Invoke-PowerBIRestMethod -Url $refreshUrl -Method Get | ConvertFrom-Json

    $recentRefreshes = $refreshHistory.value | ForEach-Object {
        $duration = if ($_.startTime -and $_.endTime) {
            ([DateTime]$_.endTime - [DateTime]$_.startTime).TotalMinutes
        } else { 0 }

        [PSCustomObject]@{
            RequestId = $_.requestId
            Status = $_.status
            StartTime = $_.startTime
            EndTime = $_.endTime
            Duration = [math]::Round($duration, 2)
            RefreshType = $_.refreshType
        }
    }

    Write-Host "Recent Refresh Statistics:"
    Write-Host "Total Refreshes Analyzed: $($recentRefreshes.Count)"

    $completedRefreshes = $recentRefreshes | Where-Object { $_.Status -eq "Completed" }
    if ($completedRefreshes.Count -gt 0) {
        $avgDuration = ($completedRefreshes | Measure-Object -Property Duration -Average).Average
        Write-Host "Average Refresh Duration: $([math]::Round($avgDuration, 2)) minutes"
    }

    $testResults.Tests += @{
        TestName = "Refresh History Analysis"
        TotalRefreshes = $recentRefreshes.Count
        CompletedRefreshes = $completedRefreshes.Count
        FailedRefreshes = ($recentRefreshes | Where-Object { $_.Status -eq "Failed" }).Count
        AvgDuration = if ($completedRefreshes.Count -gt 0) {
            [math]::Round(($completedRefreshes | Measure-Object -Property Duration -Average).Average, 2)
        } else { 0 }
        RecentRefreshes = $recentRefreshes | Select-Object -First 10
    }
}
catch {
    Write-Warning "Failed to analyze refresh history: $_"
}

Write-Host ""

#endregion

#region Generate Report

Write-Host "Generating Performance Report..." -ForegroundColor Green

# Save results to JSON
$testResults | ConvertTo-Json -Depth 10 | Out-File -FilePath $OutputPath
Write-Host "Results saved to: $OutputPath" -ForegroundColor Cyan

# Generate HTML report
$htmlReport = @"
<!DOCTYPE html>
<html>
<head>
    <title>Power BI Performance Test Results</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; background-color: #f5f5f5; }
        .container { max-width: 1200px; margin: 0 auto; background-color: white; padding: 20px; box-shadow: 0 0 10px rgba(0,0,0,0.1); }
        h1 { color: #333; border-bottom: 2px solid #f2c811; padding-bottom: 10px; }
        h2 { color: #555; margin-top: 30px; }
        table { width: 100%; border-collapse: collapse; margin: 20px 0; }
        th, td { padding: 12px; text-align: left; border-bottom: 1px solid #ddd; }
        th { background-color: #f2c811; color: white; }
        tr:hover { background-color: #f5f5f5; }
        .success { color: green; font-weight: bold; }
        .warning { color: orange; font-weight: bold; }
        .error { color: red; font-weight: bold; }
        .metric { display: inline-block; margin: 10px 20px; }
        .metric-label { font-size: 14px; color: #777; }
        .metric-value { font-size: 24px; font-weight: bold; color: #333; }
    </style>
</head>
<body>
    <div class="container">
        <h1>Power BI Performance Test Results</h1>
        <p><strong>Test Date:</strong> $($testResults.TestDate)</p>
        <p><strong>Workspace ID:</strong> $($testResults.WorkspaceId)</p>
        <p><strong>Dataset ID:</strong> $($testResults.DatasetId)</p>
"@

if ($metricsResult) {
    $htmlReport += @"
        <h2>Dataset Metrics</h2>
        <div>
            <div class="metric">
                <div class="metric-label">Success Rate</div>
                <div class="metric-value $(if ($metricsResult.SuccessRate -ge 95) { 'success' } elseif ($metricsResult.SuccessRate -ge 80) { 'warning' } else { 'error' })">$($metricsResult.SuccessRate)%</div>
            </div>
            <div class="metric">
                <div class="metric-label">Avg Refresh Duration</div>
                <div class="metric-value">$($metricsResult.AvgRefreshDuration)s</div>
            </div>
            <div class="metric">
                <div class="metric-label">Total Refreshes</div>
                <div class="metric-value">$($metricsResult.TotalRefreshes)</div>
            </div>
        </div>
"@
}

$htmlReport += @"
        <h2>Query Performance Tests</h2>
        <table>
            <tr>
                <th>Test Name</th>
                <th>Iterations</th>
                <th>Avg Duration (ms)</th>
                <th>Min Duration (ms)</th>
                <th>Max Duration (ms)</th>
                <th>Success Rate</th>
            </tr>
"@

foreach ($test in $testResults.Tests | Where-Object { $_.Iterations -ne $null }) {
    $statusClass = if ($test.SuccessRate -eq 100) { "success" } elseif ($test.SuccessRate -ge 80) { "warning" } else { "error" }

    $htmlReport += @"
            <tr>
                <td>$($test.TestName)</td>
                <td>$($test.Iterations)</td>
                <td>$($test.AvgDuration)</td>
                <td>$($test.MinDuration)</td>
                <td>$($test.MaxDuration)</td>
                <td class="$statusClass">$($test.SuccessRate)%</td>
            </tr>
"@
}

$htmlReport += @"
        </table>
    </div>
</body>
</html>
"@

$htmlPath = $OutputPath -replace '\.json$', '.html'
$htmlReport | Out-File -FilePath $htmlPath
Write-Host "HTML report saved to: $htmlPath" -ForegroundColor Cyan

#endregion

Write-Host ""
Write-Host "Performance Testing Completed!" -ForegroundColor Green
Write-Host "===============================" -ForegroundColor Green
