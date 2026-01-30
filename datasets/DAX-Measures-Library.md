# DAX Measures Library for Enterprise Deployment

## Time Intelligence Measures

### Year-to-Date (YTD) Sales
```dax
YTD Sales =
CALCULATE(
    [Total Sales],
    DATESYTD(DimDate[Date])
)
```

### Quarter-to-Date (QTD) Sales
```dax
QTD Sales =
CALCULATE(
    [Total Sales],
    DATESQTD(DimDate[Date])
)
```

### Month-to-Date (MTD) Sales
```dax
MTD Sales =
CALCULATE(
    [Total Sales],
    DATESMTD(DimDate[Date])
)
```

### Prior Year Sales
```dax
Prior Year Sales =
CALCULATE(
    [Total Sales],
    SAMEPERIODLASTYEAR(DimDate[Date])
)
```

### Year-over-Year Growth
```dax
YoY Growth % =
VAR CurrentSales = [Total Sales]
VAR PriorSales = [Prior Year Sales]
RETURN
    DIVIDE(CurrentSales - PriorSales, PriorSales, 0)
```

### Moving Average (3 Months)
```dax
Moving Average 3M =
AVERAGEX(
    DATESINPERIOD(
        DimDate[Date],
        LASTDATE(DimDate[Date]),
        -3,
        MONTH
    ),
    [Total Sales]
)
```

### Rolling 12 Months Sales
```dax
Rolling 12M Sales =
CALCULATE(
    [Total Sales],
    DATESINPERIOD(
        DimDate[Date],
        LASTDATE(DimDate[Date]),
        -12,
        MONTH
    )
)
```

## Sales Performance Measures

### Total Sales
```dax
Total Sales = SUM(FactSales[SalesAmount])
```

### Total Cost
```dax
Total Cost = SUM(FactSales[TotalCost])
```

### Gross Profit
```dax
Gross Profit = [Total Sales] - [Total Cost]
```

### Gross Profit Margin %
```dax
Gross Profit Margin % =
DIVIDE([Gross Profit], [Total Sales], 0)
```

### Average Order Value
```dax
Average Order Value =
AVERAGEX(FactSales, FactSales[SalesAmount])
```

### Order Count
```dax
Order Count = DISTINCTCOUNT(FactSales[SalesOrderID])
```

### Units Sold
```dax
Units Sold = SUM(FactSales[Quantity])
```

## Customer Analytics Measures

### Total Customers
```dax
Total Customers = DISTINCTCOUNT(FactSales[CustomerID])
```

### New Customers
```dax
New Customers =
VAR CurrentPeriodCustomers =
    VALUES(FactSales[CustomerID])
VAR PreviousPeriodCustomers =
    CALCULATETABLE(
        VALUES(FactSales[CustomerID]),
        DATEADD(DimDate[Date], -1, YEAR)
    )
RETURN
    COUNTROWS(
        EXCEPT(CurrentPeriodCustomers, PreviousPeriodCustomers)
    )
```

### Customer Retention Rate
```dax
Customer Retention Rate =
VAR CurrentCustomers =
    CALCULATETABLE(
        VALUES(FactSales[CustomerID]),
        DATESINPERIOD(
            DimDate[Date],
            LASTDATE(DimDate[Date]),
            -6,
            MONTH
        )
    )
VAR PriorCustomers =
    CALCULATETABLE(
        VALUES(FactSales[CustomerID]),
        DATESINPERIOD(
            DimDate[Date],
            DATEADD(LASTDATE(DimDate[Date]), -6, MONTH),
            -6,
            MONTH
        )
    )
VAR RetainedCustomers =
    COUNTROWS(INTERSECT(CurrentCustomers, PriorCustomers))
VAR TotalPriorCustomers = COUNTROWS(PriorCustomers)
RETURN
    DIVIDE(RetainedCustomers, TotalPriorCustomers, 0)
```

### Sales per Customer
```dax
Sales per Customer =
DIVIDE([Total Sales], [Total Customers], 0)
```

### Customer Lifetime Value (CLV)
```dax
Customer Lifetime Value =
AVERAGEX(
    VALUES(DimCustomer[CustomerID]),
    CALCULATE([Total Sales])
)
```

## Product Performance Measures

### Total Products Sold
```dax
Total Products Sold = DISTINCTCOUNT(FactSales[ProductID])
```

### Top Product Sales
```dax
Top Product Sales =
CALCULATE(
    [Total Sales],
    TOPN(10, ALL(DimProduct[ProductName]), [Total Sales], DESC)
)
```

### Product Penetration Rate
```dax
Product Penetration Rate =
VAR CustomersWithProduct =
    CALCULATE(
        DISTINCTCOUNT(FactSales[CustomerID]),
        FactSales[ProductID] = SELECTEDVALUE(DimProduct[ProductID])
    )
VAR TotalCustomers = [Total Customers]
RETURN
    DIVIDE(CustomersWithProduct, TotalCustomers, 0)
```

### Average Products per Order
```dax
Average Products per Order =
DIVIDE(
    DISTINCTCOUNT(FactSales[ProductID]),
    DISTINCTCOUNT(FactSales[SalesOrderID]),
    0
)
```

## Territory Performance Measures

### Territory Sales Contribution %
```dax
Territory Sales Contribution % =
DIVIDE(
    [Total Sales],
    CALCULATE([Total Sales], ALL(DimTerritory)),
    0
)
```

### Territory Rank
```dax
Territory Rank =
RANKX(
    ALL(DimTerritory[TerritoryName]),
    [Total Sales],
    ,
    DESC,
    DENSE
)
```

### Top Territory Indicator
```dax
Is Top 5 Territory =
IF([Territory Rank] <= 5, "Yes", "No")
```

## Advanced Analytical Measures

### Sales Forecast (Linear Regression)
```dax
Sales Forecast =
VAR HistoricalData =
    ADDCOLUMNS(
        VALUES(DimDate[Date]),
        "Sales", [Total Sales],
        "Period", DATEDIFF(MIN(DimDate[Date]), DimDate[Date], DAY)
    )
VAR N = COUNTROWS(HistoricalData)
VAR SumX = SUMX(HistoricalData, [Period])
VAR SumY = SUMX(HistoricalData, [Sales])
VAR SumXY = SUMX(HistoricalData, [Period] * [Sales])
VAR SumX2 = SUMX(HistoricalData, [Period] * [Period])
VAR Slope = DIVIDE((N * SumXY) - (SumX * SumY), (N * SumX2) - (SumX * SumX))
VAR Intercept = DIVIDE(SumY - (Slope * SumX), N)
VAR CurrentPeriod = DATEDIFF(MIN(DimDate[Date]), MAX(DimDate[Date]), DAY)
RETURN
    Intercept + (Slope * CurrentPeriod)
```

### Pareto Analysis (80/20 Rule)
```dax
Pareto % =
VAR CurrentProductSales = [Total Sales]
VAR AllProductsSales =
    ADDCOLUMNS(
        ALL(DimProduct[ProductID]),
        "ProductSales", [Total Sales]
    )
VAR RankedProducts =
    FILTER(
        AllProductsSales,
        [ProductSales] >= CurrentProductSales
    )
VAR CumulativeSales = SUMX(RankedProducts, [ProductSales])
VAR TotalSales = SUMX(AllProductsSales, [ProductSales])
RETURN
    DIVIDE(CumulativeSales, TotalSales, 0)
```

### ABC Classification
```dax
ABC Classification =
VAR ParetoValue = [Pareto %]
RETURN
    SWITCH(
        TRUE(),
        ParetoValue <= 0.80, "A",
        ParetoValue <= 0.95, "B",
        "C"
    )
```

### Sales Variance
```dax
Sales Variance = [Total Sales] - [Prior Year Sales]
```

### Sales Variance %
```dax
Sales Variance % =
DIVIDE([Sales Variance], [Prior Year Sales], 0)
```

## Dynamic Measures with Field Parameters

### Dynamic Measure Selector
```dax
Dynamic Measure =
SWITCH(
    SELECTEDVALUE('Measure Selection'[Measure]),
    "Sales", [Total Sales],
    "Profit", [Gross Profit],
    "Margin", [Gross Profit Margin %],
    "Customers", [Total Customers],
    [Total Sales]
)
```

## Conditional Formatting Measures

### Sales Status
```dax
Sales Status =
VAR YoYGrowth = [YoY Growth %]
RETURN
    SWITCH(
        TRUE(),
        YoYGrowth > 0.1, "Excellent",
        YoYGrowth > 0, "Good",
        YoYGrowth > -0.05, "Fair",
        "Poor"
    )
```

### KPI Status Color
```dax
KPI Color =
VAR Status = [Sales Status]
RETURN
    SWITCH(
        Status,
        "Excellent", "#00B050",
        "Good", "#92D050",
        "Fair", "#FFC000",
        "#FF0000"
    )
```

## Security Measures (for RLS Testing)

### Allowed Sales
```dax
Allowed Sales =
IF(
    ISEMPTY(
        FILTER(
            VALUES(DimTerritory[TerritoryRegion]),
            VALUES(DimTerritory[TerritoryRegion]) IN {USERNAME()}
        )
    ),
    BLANK(),
    [Total Sales]
)
```

## Performance Optimization Tips

1. **Use Variables**: Store intermediate calculations in variables for better performance
2. **Avoid Calculated Columns**: Use measures instead when possible
3. **Use SELECTEDVALUE**: More efficient than VALUES() when expecting single values
4. **Filter Early**: Apply filters before expensive calculations
5. **Use TREATAS**: More efficient than FILTER in many scenarios
6. **Avoid Complex Iterators**: Use SUMMARIZE or ADDCOLUMNS efficiently
7. **Test with DAX Studio**: Analyze query performance and server timings
8. **Use Aggregations**: Pre-aggregate data at higher grain levels
9. **Minimize Context Transitions**: Use CALCULATE judiciously
10. **Use Measure Dependencies**: Reference existing measures to avoid duplication

## Best Practices

1. **Naming Conventions**: Use clear, consistent naming (e.g., "Total Sales" not "Sales_Total")
2. **Display Folders**: Organize measures in logical folders
3. **Format Strings**: Always define appropriate format strings
4. **Documentation**: Comment complex DAX with explanations
5. **Error Handling**: Use DIVIDE with default values, IFERROR, ISBLANK
6. **Testing**: Test measures with various filter contexts
7. **Versioning**: Track measure changes in source control
8. **Code Review**: Have DAX reviewed by team members
9. **Reusability**: Create base measures that can be referenced by others
10. **Incremental Development**: Build complex measures step by step
