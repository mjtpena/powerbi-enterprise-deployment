# Power BI Performance Optimization Guide

## Overview

This guide provides comprehensive strategies for optimizing Power BI performance in enterprise deployments. Performance optimization is critical for ensuring fast report load times, efficient data refreshes, and a positive user experience.

## Performance Monitoring

### Key Metrics to Monitor

1. **Report Load Time**: Time from report open to visual rendering
2. **Query Duration**: Time to execute DAX queries
3. **Refresh Duration**: Time to complete dataset refresh
4. **Memory Usage**: Dataset size in memory
5. **CPU Usage**: Processing power consumed
6. **Query Count**: Number of queries per session

### Tools for Performance Analysis

#### 1. Performance Analyzer (Power BI Desktop)
```
View > Performance Analyzer
1. Start recording
2. Interact with report
3. Stop recording
4. Analyze visual query times
```

#### 2. DAX Studio
- Query performance analysis
- Server timings
- VertiPaq Analyzer for model statistics
- Query plans

#### 3. SQL Server Profiler
- Trace Analysis Services queries
- Monitor refresh operations
- Identify bottlenecks

## Data Model Optimization

### 1. Star Schema Design

**Best Practice**: Use star schema with fact and dimension tables

```
Fact Table (FactSales)
- SalesID (PK)
- DateKey (FK)
- CustomerKey (FK)
- ProductKey (FK)
- Amount
- Quantity

Dimension Tables
- DimDate (DateKey PK)
- DimCustomer (CustomerKey PK)
- DimProduct (ProductKey PK)
```

**Benefits**:
- Faster queries
- Better compression
- Easier maintenance

### 2. Remove Unnecessary Columns

**Remove columns not used in reports**:
```m
// Power Query M
let
    Source = Sql.Database("server", "database"),
    SelectColumns = Table.SelectColumns(Source, {
        "SalesID", "Date", "CustomerID", "Amount"
    })
in
    SelectColumns
```

### 3. Use Appropriate Data Types

**Optimize data types for smaller memory footprint**:
- Use integers instead of strings for IDs
- Use Date instead of DateTime when time is not needed
- Use smallest numeric type that fits your data

### 4. Avoid Calculated Columns

**Bad Practice**:
```dax
-- Calculated Column (stored in memory)
Profit Margin =
DIVIDE(
    FactSales[SalesAmount] - FactSales[Cost],
    FactSales[SalesAmount]
)
```

**Good Practice**:
```dax
-- Measure (calculated on demand)
Profit Margin =
VAR TotalSales = SUM(FactSales[SalesAmount])
VAR TotalCost = SUM(FactSales[Cost])
RETURN
    DIVIDE(TotalSales - TotalCost, TotalSales, 0)
```

### 5. Disable Auto Date/Time

**Settings > Options > Data Load**:
- Uncheck "Auto date/time"
- Create explicit date table instead

### 6. Use Integers for Relationships

**Relationships should be on integer columns**:
```sql
-- Good: Integer key
CustomerKey INT PRIMARY KEY

-- Avoid: String key
CustomerCode VARCHAR(50) PRIMARY KEY
```

## DAX Optimization

### 1. Use Variables

**Bad**:
```dax
Profit Margin % =
DIVIDE(
    SUM(FactSales[SalesAmount]) - SUM(FactSales[Cost]),
    SUM(FactSales[SalesAmount]),
    0
)
```

**Good**:
```dax
Profit Margin % =
VAR TotalSales = SUM(FactSales[SalesAmount])
VAR TotalCost = SUM(FactSales[Cost])
VAR Profit = TotalSales - TotalCost
RETURN
    DIVIDE(Profit, TotalSales, 0)
```

### 2. Avoid Iterators When Possible

**Slow**:
```dax
Total Sales =
SUMX(
    FactSales,
    FactSales[Quantity] * FactSales[Price]
)
```

**Fast** (if calculated in source):
```dax
Total Sales = SUM(FactSales[SalesAmount])
```

### 3. Use SELECTEDVALUE Instead of VALUES

**Less Efficient**:
```dax
Current Product =
IF(
    HASONEVALUE(DimProduct[ProductName]),
    VALUES(DimProduct[ProductName]),
    "Multiple Products"
)
```

**More Efficient**:
```dax
Current Product =
SELECTEDVALUE(
    DimProduct[ProductName],
    "Multiple Products"
)
```

### 4. Filter Early in Calculations

**Less Efficient**:
```dax
High Value Sales =
CALCULATE(
    SUM(FactSales[SalesAmount]),
    FactSales[SalesAmount] > 1000
)
```

**More Efficient**:
```dax
High Value Sales =
VAR HighValueTable =
    FILTER(
        FactSales,
        FactSales[SalesAmount] > 1000
    )
RETURN
    SUMX(HighValueTable, FactSales[SalesAmount])
```

### 5. Avoid Complex IF Statements

**Bad**:
```dax
Status =
IF(
    [Sales] > 1000000, "Excellent",
    IF(
        [Sales] > 500000, "Good",
        IF(
            [Sales] > 100000, "Average",
            "Poor"
        )
    )
)
```

**Good**:
```dax
Status =
SWITCH(
    TRUE(),
    [Sales] > 1000000, "Excellent",
    [Sales] > 500000, "Good",
    [Sales] > 100000, "Average",
    "Poor"
)
```

### 6. Use DIVIDE for Safety and Performance

**Instead of**:
```dax
Margin = [Profit] / [Sales]
```

**Use**:
```dax
Margin = DIVIDE([Profit], [Sales], 0)
```

## Query Optimization

### 1. Reduce Visual Count

**Recommendations**:
- Limit visuals per page to 10-15
- Use drill-through instead of multiple pages
- Implement bookmarks for different views

### 2. Optimize Filters

**Best Practices**:
- Use slicers with "Select All" option disabled
- Limit date range filters to 2-3 years
- Use visual-level filters when possible
- Avoid page-level filters on large tables

### 3. Use Query Reduction

**File > Options > Query reduction**:
- Enable "Reduce number of queries sent by"
- Check "Adding a filter"
- Check "Changing a slicer"
- Check "Applying drill-down filter"

### 4. Implement Aggregations

**Create aggregation table**:
```dax
Agg_Sales_Monthly =
SUMMARIZECOLUMNS(
    DimDate[Year],
    DimDate[Month],
    DimProduct[Category],
    "Total Sales", SUM(FactSales[SalesAmount]),
    "Total Quantity", SUM(FactSales[Quantity])
)
```

**Configure in model**:
1. Create aggregation table
2. Set storage mode to Import
3. Configure aggregation relationships
4. Hide base table from report view

## Data Source Optimization

### 1. SQL Query Optimization

**Use query folding when possible**:
```m
// This folds to SQL
let
    Source = Sql.Database("server", "database"),
    FilteredData = Table.SelectRows(Source, each [Date] >= #date(2023, 1, 1)),
    SelectedColumns = Table.SelectColumns(FilteredData, {"ID", "Amount"})
in
    SelectedColumns
```

**Check query folding**:
- Right-click step in Power Query
- Select "View Native Query"
- If available, query folding works

### 2. Use Views or Stored Procedures

**Create view in SQL**:
```sql
CREATE VIEW vw_Sales AS
SELECT
    s.SalesID,
    s.Date,
    s.CustomerID,
    c.CustomerName,
    s.Amount
FROM FactSales s
INNER JOIN DimCustomer c ON s.CustomerID = c.CustomerID
WHERE s.Date >= DATEADD(YEAR, -3, GETDATE());
```

**Reference in Power BI**:
```m
Source = Sql.Database("server", "database"){[Schema="dbo",Item="vw_Sales"]}[Data]
```

### 3. Incremental Refresh

**Configure incremental refresh**:
1. Create RangeStart and RangeEnd parameters
2. Filter table using parameters
3. Configure incremental refresh policy
4. Publish to Power BI Service

```m
// Filter with parameters
let
    Source = Sql.Database("server", "database"),
    FilteredRows = Table.SelectRows(
        Source,
        each [Date] >= RangeStart and [Date] < RangeEnd
    )
in
    FilteredRows
```

**Incremental refresh settings**:
- Archive data: 3 years
- Incremental data: 7 days
- Detect data changes: Yes

### 4. DirectQuery vs Import

**Use Import when**:
- Dataset < 10 GB
- Data changes infrequently
- Query performance is critical
- Users need complex DAX calculations

**Use DirectQuery when**:
- Dataset > 10 GB
- Real-time data required
- Row-level security at source
- Cannot import due to policy

**Composite models**: Mix Import and DirectQuery
- Import dimension tables
- DirectQuery fact tables
- Use aggregations for performance

## Report Design Optimization

### 1. Optimize Visuals

**Best Practices**:
- Use native visuals over custom visuals when possible
- Limit data points (< 10,000 per visual)
- Disable tooltips on visuals with many data points
- Use small multiples instead of many individual visuals

### 2. Reduce Visual Interactions

**Disable unnecessary interactions**:
1. Format > Edit interactions
2. Disable interactions between unrelated visuals
3. Reduces query count

### 3. Use Field Parameters

**Create field parameter for dynamic visuals**:
```dax
Measure Selection = {
    ("Sales", NAMEOF('Measures'[Total Sales]), 0),
    ("Profit", NAMEOF('Measures'[Total Profit]), 1),
    ("Margin", NAMEOF('Measures'[Profit Margin %]), 2)
}
```

**Benefits**:
- Single visual instead of multiple
- Fewer queries
- Better performance

### 4. Implement Bookmarks

**Use bookmarks for views**:
- Create different report views
- Toggle visibility instead of separate pages
- Reduces page count
- Improves navigation

## Refresh Optimization

### 1. Optimize Data Source Queries

**SQL optimization**:
```sql
-- Add indexes
CREATE NONCLUSTERED INDEX IX_FactSales_Date
ON FactSales(Date) INCLUDE (Amount, Quantity);

-- Update statistics
UPDATE STATISTICS FactSales WITH FULLSCAN;

-- Use appropriate isolation level
SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
```

### 2. Parallel Processing

**Enable parallel loading**:
```m
Table.Buffer(Source) // Forces parallel loading
```

**Configure in dataset settings**:
- Max connections: 10
- Enable parallel loading

### 3. Schedule Wisely

**Best practices**:
- Schedule during off-peak hours
- Stagger refresh times for multiple datasets
- Use incremental refresh for large datasets
- Set up refresh failure notifications

### 4. Partition Large Tables

**For Premium workspaces**:
```json
{
  "name": "FactSales_2023",
  "source": {
    "expression": [
      "SELECT * FROM FactSales",
      "WHERE YEAR(Date) = 2023"
    ]
  }
}
```

**Benefits**:
- Parallel partition refresh
- Refresh only changed partitions
- Faster overall refresh

## Memory Optimization

### 1. VertiPaq Compression

**Understand cardinality**:
- Low cardinality: Better compression
- High cardinality: Poor compression

**Optimize for compression**:
```dax
-- Instead of: Transaction ID (high cardinality, poor compression)
-- Use: Transaction Date (lower cardinality, better compression)
```

### 2. Reduce Dataset Size

**Techniques**:
1. Remove unused columns
2. Remove duplicate rows
3. Split large tables
4. Use calculated tables sparingly
5. Archive old data

### 3. Monitor Memory Usage

**DAX Studio query**:
```dax
EVALUATE
SUMMARIZECOLUMNS(
    'Table'[TableName],
    "Rows", COUNTROWS('Table'),
    "Size KB", DIVIDE(COLUMNSIZE('Table'[Column]), 1024, 0)
)
```

## RLS Performance

### 1. Apply RLS on Dimension Tables

**Better Performance**:
```dax
-- Filter on DimTerritory
[TerritoryID] IN {1, 2, 3}
```

**Worse Performance**:
```dax
-- Filter on FactSales
[TerritoryID] IN VALUES(SecurityMapping[TerritoryID])
```

### 2. Use Integer Filters

**Fast**:
```dax
[TerritoryID] = 1
```

**Slow**:
```dax
[TerritoryName] = "North America"
```

### 3. Minimize Security Table Size

- Keep security mapping table small
- Index security table in source database
- Cache security lookups in variables

## Monitoring and Alerting

### 1. Set Up Capacity Metrics

**Monitor in Power BI Service**:
- Capacity utilization
- Query durations
- Refresh durations
- Failures

### 2. Use Power BI REST API

**Monitor programmatically**:
```python
# Get refresh history
response = client.get_dataset_refresh_history(workspace_id, dataset_id)
for refresh in response:
    if refresh['status'] == 'Failed':
        send_alert(refresh['error'])
```

### 3. Create Performance Dashboards

**Track metrics**:
- Average query duration by report
- Refresh success rate
- Dataset size trends
- User activity patterns

## Troubleshooting

### Common Issues

1. **Slow Report Loading**
   - Check visual count
   - Review DAX measures
   - Enable query reduction
   - Use Performance Analyzer

2. **Long Refresh Times**
   - Implement incremental refresh
   - Optimize source queries
   - Check data source performance
   - Consider DirectQuery

3. **Memory Errors**
   - Reduce dataset size
   - Remove unused columns
   - Split large tables
   - Use Premium capacity

4. **Timeout Errors**
   - Increase timeout settings
   - Optimize DAX calculations
   - Reduce data volume
   - Use aggregations

## Performance Testing

### Test Plan Template

```yaml
performance_tests:
  - name: "Report Load Time"
    target: "< 3 seconds"
    measurement: "Time to first visual render"

  - name: "Slicer Interaction"
    target: "< 1 second"
    measurement: "Time from slicer change to visual update"

  - name: "Dataset Refresh"
    target: "< 30 minutes"
    measurement: "Total refresh duration"

  - name: "Concurrent Users"
    target: "50 users without degradation"
    measurement: "Query response time under load"
```

### Automated Testing Script

```powershell
# Performance test script
$reportUrl = "https://app.powerbi.com/groups/$workspaceId/reports/$reportId"
$iterations = 10

$results = @()

for ($i = 1; $i -le $iterations; $i++) {
    $startTime = Get-Date

    # Simulate report load (implement actual loading logic)
    Invoke-WebRequest -Uri $reportUrl -Method GET

    $endTime = Get-Date
    $duration = ($endTime - $startTime).TotalSeconds

    $results += [PSCustomObject]@{
        Iteration = $i
        Duration = $duration
    }
}

$avgDuration = ($results | Measure-Object -Property Duration -Average).Average
Write-Host "Average load time: $avgDuration seconds"
```

## Checklist

### Pre-Deployment Performance Checklist

- [ ] Data model uses star schema
- [ ] Unnecessary columns removed
- [ ] Appropriate data types used
- [ ] Calculated columns minimized
- [ ] Auto date/time disabled
- [ ] Relationships on integer keys
- [ ] DAX measures use variables
- [ ] Visual count < 15 per page
- [ ] Query reduction enabled
- [ ] Aggregations configured (if applicable)
- [ ] Incremental refresh enabled (if applicable)
- [ ] RLS applied efficiently
- [ ] Performance tested with realistic data
- [ ] Refresh schedule optimized
- [ ] Monitoring and alerts configured

## Additional Resources

- [Power BI Performance Best Practices](https://docs.microsoft.com/power-bi/guidance/power-bi-optimization)
- [DAX Optimization Guide](https://www.sqlbi.com/articles/optimizing-dax-expressions/)
- [VertiPaq Analyzer](https://www.sqlbi.com/tools/vertipaq-analyzer/)
- [DAX Studio](https://daxstudio.org/)
