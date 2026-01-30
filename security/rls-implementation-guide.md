# Row-Level Security (RLS) Implementation Guide

## Overview

Row-Level Security (RLS) in Power BI allows you to restrict data access for specific users at the row level. This is critical for enterprise deployments where different users should see different subsets of data.

## RLS Architecture

### 1. Static RLS
Static RLS uses predefined filter expressions that don't change based on the user.

**Example:**
```dax
[Region] = "North America"
```

### 2. Dynamic RLS
Dynamic RLS uses DAX functions that return user-specific values.

**Example:**
```dax
[Email] = USERPRINCIPALNAME()
```

### 3. Hybrid RLS
Combines static and dynamic filtering for complex scenarios.

## Implementation Steps

### Step 1: Design Security Model

Create a security mapping table if using dynamic RLS:

```sql
CREATE TABLE SecurityMapping (
    UserEmail NVARCHAR(255),
    TerritoryID INT,
    Region NVARCHAR(100),
    Department NVARCHAR(100),
    AccessLevel NVARCHAR(50)
);

-- Insert mappings
INSERT INTO SecurityMapping VALUES
('john.doe@company.com', 1, 'North America', 'Sales', 'Manager'),
('jane.smith@company.com', 2, 'Europe', 'Sales', 'Manager'),
('bob.jones@company.com', 3, 'Asia Pacific', 'Sales', 'Representative');
```

### Step 2: Create Roles in Power BI Desktop

1. Go to **Modeling** tab > **Manage Roles**
2. Click **Create** to add a new role
3. Select the table to filter
4. Enter the DAX filter expression
5. Save the role

### Step 3: Common RLS Patterns

#### Pattern 1: User-Based Territory Access
```dax
-- DimTerritory table filter
[ManagerEmail] = USERPRINCIPALNAME()
```

#### Pattern 2: Security Table Lookup
```dax
-- DimTerritory table filter
[TerritoryID] IN
    CALCULATETABLE(
        VALUES(SecurityMapping[TerritoryID]),
        SecurityMapping[UserEmail] = USERPRINCIPALNAME()
    )
```

#### Pattern 3: Multiple Region Access
```dax
-- DimTerritory table filter
VAR UserEmail = USERPRINCIPALNAME()
VAR AllowedRegions =
    CALCULATETABLE(
        VALUES(SecurityMapping[Region]),
        SecurityMapping[UserEmail] = UserEmail
    )
RETURN
    [Region] IN AllowedRegions
```

#### Pattern 4: Hierarchical Access (Managers see their team's data)
```dax
-- DimCustomer table filter
VAR CurrentUser = USERPRINCIPALNAME()
VAR IsManager =
    CALCULATE(
        COUNTROWS(SecurityMapping),
        SecurityMapping[UserEmail] = CurrentUser,
        SecurityMapping[AccessLevel] = "Manager"
    ) > 0
VAR AllowedCustomers =
    IF(
        IsManager,
        CALCULATETABLE(
            VALUES(DimCustomer[CustomerID]),
            SecurityMapping[Department] =
                LOOKUPVALUE(
                    SecurityMapping[Department],
                    SecurityMapping[UserEmail], CurrentUser
                )
        ),
        CALCULATETABLE(
            VALUES(DimCustomer[CustomerID]),
            DimCustomer[AccountManager] = CurrentUser
        )
    )
RETURN
    [CustomerID] IN AllowedCustomers
```

#### Pattern 5: Time-Based Access
```dax
-- DimDate table filter
[Date] >= DATE(YEAR(TODAY())-1, 1, 1)
```

#### Pattern 6: Exclude Test Data
```dax
-- DimCustomer table filter
[CustomerType] <> "Test"
```

### Step 4: Test RLS in Power BI Desktop

1. Go to **Modeling** tab > **View as Roles**
2. Select the role(s) to test
3. Optionally specify **Other user** to test dynamic RLS
4. Verify that data is filtered correctly

### Step 5: Assign Users to Roles in Power BI Service

1. Navigate to the workspace in Power BI Service
2. Find the dataset and click **...** (More options)
3. Select **Security**
4. Add users or groups to each role
5. Click **Save**

## Advanced Scenarios

### Using CUSTOMDATA()

CustomData allows passing parameters from embedding applications:

```dax
-- DimProduct table filter
[Category] IN {CUSTOMDATA()}
```

Application code:
```csharp
var embedConfig = new EmbedConfig()
{
    CustomData = "Electronics,Computers"
};
```

### Bi-Directional Filtering with RLS

When using bi-directional relationships, be careful about filter propagation:

```dax
-- Apply RLS on dimension table for better performance
-- Filter on DimTerritory instead of FactSales
[TerritoryID] IN VALUES(SecurityMapping[TerritoryID])
```

### RLS with Aggregations

Ensure RLS is applied correctly when using aggregation tables:

1. Apply RLS to base tables
2. Test that aggregations respect RLS filters
3. Monitor performance with and without aggregations

## Performance Optimization

### Best Practices

1. **Filter on Dimension Tables**: Apply RLS on dimension tables rather than fact tables for better performance
2. **Use Integer Filters**: Filter on integer keys rather than strings when possible
3. **Minimize Complex DAX**: Keep RLS expressions simple and efficient
4. **Use Variables**: Store intermediate results in variables
5. **Index Security Tables**: Ensure security mapping tables are indexed in the source database

### Performance Testing

```dax
-- Measure RLS Impact
RLS Performance Test =
VAR StartTime = NOW()
VAR Result = [Total Sales]
VAR EndTime = NOW()
VAR Duration = DATEDIFF(StartTime, EndTime, SECOND)
RETURN
    Duration
```

## Security Mapping Table Design

### Recommended Schema

```sql
CREATE TABLE SecurityMapping (
    MappingID INT PRIMARY KEY IDENTITY(1,1),
    UserPrincipalName NVARCHAR(255) NOT NULL,
    SecurityDimensionKey INT NOT NULL,
    SecurityDimensionType NVARCHAR(50) NOT NULL, -- e.g., 'Territory', 'Customer', 'Product'
    EffectiveDate DATE NOT NULL,
    ExpirationDate DATE NULL,
    CreatedBy NVARCHAR(255) NOT NULL,
    CreatedDate DATETIME NOT NULL DEFAULT GETDATE(),
    ModifiedBy NVARCHAR(255) NULL,
    ModifiedDate DATETIME NULL
);

-- Index for performance
CREATE NONCLUSTERED INDEX IX_SecurityMapping_User
ON SecurityMapping(UserPrincipalName)
INCLUDE (SecurityDimensionKey, SecurityDimensionType);

-- Index for date filtering
CREATE NONCLUSTERED INDEX IX_SecurityMapping_Dates
ON SecurityMapping(EffectiveDate, ExpirationDate)
WHERE ExpirationDate IS NULL OR ExpirationDate >= GETDATE();
```

### Time-Based Security Mapping

```dax
-- DimTerritory table filter with time-based mapping
VAR CurrentUser = USERPRINCIPALNAME()
VAR Today = TODAY()
VAR AllowedTerritories =
    CALCULATETABLE(
        VALUES(SecurityMapping[SecurityDimensionKey]),
        SecurityMapping[UserPrincipalName] = CurrentUser,
        SecurityMapping[SecurityDimensionType] = "Territory",
        SecurityMapping[EffectiveDate] <= Today,
        OR(
            ISBLANK(SecurityMapping[ExpirationDate]),
            SecurityMapping[ExpirationDate] >= Today
        )
    )
RETURN
    [TerritoryID] IN AllowedTerritories
```

## Testing Strategy

### 1. Unit Testing

Create test cases for each role:

```json
{
  "testCases": [
    {
      "role": "Sales_Region_NA",
      "user": "test.na@company.com",
      "expectedRowCount": 1500,
      "expectedTerritories": ["US", "Canada"],
      "expectedTotalSales": 1500000
    },
    {
      "role": "Sales_Manager",
      "user": "manager@company.com",
      "expectedRowCount": 5000,
      "expectedSubordinates": 5,
      "expectedTotalSales": 5000000
    }
  ]
}
```

### 2. Integration Testing

Test with actual Azure AD accounts:

```powershell
# PowerShell script to test RLS
$testUsers = @(
    "user1@company.com",
    "user2@company.com",
    "manager@company.com"
)

foreach ($user in $testUsers) {
    Write-Host "Testing RLS for $user"
    # Use Power BI REST API to execute query as user
    # Validate results match expected values
}
```

### 3. Performance Testing

```powershell
# Test RLS performance impact
Measure-Command {
    Invoke-PowerBIRestMethod -Url $queryUrl -Method POST -Body $queryBody
}
```

## Object-Level Security (OLS)

For column-level security, use OLS (Premium feature):

```json
{
  "roles": [
    {
      "name": "HR_Department",
      "tablePermissions": [
        {
          "name": "Employee",
          "filterExpression": "[Department] = \"HR\"",
          "columnPermissions": [
            {
              "name": "Salary",
              "permission": "None"
            },
            {
              "name": "SSN",
              "permission": "None"
            }
          ]
        }
      ]
    }
  ]
}
```

## Troubleshooting

### Common Issues

1. **RLS Not Working**
   - Verify user is assigned to role in Power BI Service
   - Check if user email matches USERPRINCIPALNAME()
   - Ensure security table is refreshed

2. **Performance Issues**
   - Simplify DAX expressions
   - Apply filters on dimension tables
   - Use integer keys instead of strings
   - Check for complex many-to-many relationships

3. **Unexpected Data Visibility**
   - Test with "View as Role" in Desktop
   - Verify filter expressions
   - Check for bi-directional relationships
   - Review aggregation configurations

### Debugging RLS

```dax
-- Debug measure to show current user
Current User = USERPRINCIPALNAME()

-- Debug measure to show allowed territories
Allowed Territories =
CONCATENATEX(
    CALCULATETABLE(
        VALUES(SecurityMapping[Territory]),
        SecurityMapping[UserEmail] = USERPRINCIPALNAME()
    ),
    [Territory],
    ", "
)

-- Debug measure to count security mappings
Security Mapping Count =
CALCULATE(
    COUNTROWS(SecurityMapping),
    SecurityMapping[UserEmail] = USERPRINCIPALNAME()
)
```

## Deployment Checklist

- [ ] Document all roles and their purpose
- [ ] Create security mapping tables if needed
- [ ] Implement RLS in Power BI Desktop
- [ ] Test all roles with "View as Role"
- [ ] Test dynamic RLS with actual user accounts
- [ ] Document test results
- [ ] Review performance impact
- [ ] Publish to Power BI Service
- [ ] Assign users/groups to roles
- [ ] Verify access in Power BI Service
- [ ] Create monitoring alerts
- [ ] Document maintenance procedures
- [ ] Train users on data access scope
- [ ] Schedule periodic access reviews

## Maintenance

### Regular Tasks

1. **Monthly**: Review security mappings for accuracy
2. **Quarterly**: Audit user access and role assignments
3. **Annually**: Review RLS strategy and optimize
4. **As needed**: Update roles when organizational structure changes

### Automation Scripts

```powershell
# Script to audit RLS assignments
$workspaceId = "YOUR_WORKSPACE_ID"
$datasetId = "YOUR_DATASET_ID"

$roles = Invoke-PowerBIRestMethod `
    -Url "groups/$workspaceId/datasets/$datasetId/roles" `
    -Method GET | ConvertFrom-Json

foreach ($role in $roles.value) {
    Write-Host "Role: $($role.name)"
    Write-Host "Members: $($role.members)"
    Write-Host "---"
}
```

## References

- [Power BI Row-Level Security Documentation](https://docs.microsoft.com/power-bi/admin/service-admin-rls)
- [Dynamic RLS Best Practices](https://docs.microsoft.com/power-bi/guidance/rls-guidance)
- [DAX Functions for RLS](https://dax.guide)
