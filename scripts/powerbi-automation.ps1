# Power BI Enterprise Automation Script
# This script provides automation functions for Power BI using REST API

<#
.SYNOPSIS
    Comprehensive PowerShell automation for Power BI Enterprise deployment

.DESCRIPTION
    This script provides functions for:
    - Authentication with Power BI Service
    - Dataset refresh operations
    - Report deployment
    - RLS management
    - Workspace administration
    - Monitoring and alerts

.NOTES
    Author: Power BI DevOps Team
    Version: 1.0.0
    Requires: PowerShell 7.0+, MicrosoftPowerBIMgmt module
#>

# Import required modules
Import-Module MicrosoftPowerBIMgmt -ErrorAction Stop

#region Authentication

<#
.SYNOPSIS
    Authenticate to Power BI Service using Service Principal
#>
function Connect-PowerBIServicePrincipal {
    param(
        [Parameter(Mandatory=$true)]
        [string]$TenantId,

        [Parameter(Mandatory=$true)]
        [string]$ClientId,

        [Parameter(Mandatory=$true)]
        [string]$ClientSecret
    )

    try {
        $SecurePassword = ConvertTo-SecureString $ClientSecret -AsPlainText -Force
        $Credential = New-Object System.Management.Automation.PSCredential($ClientId, $SecurePassword)

        Connect-PowerBIServiceAccount -ServicePrincipal -Credential $Credential -TenantId $TenantId

        Write-Host "Successfully authenticated to Power BI Service" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to authenticate: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Authenticate to Power BI Service using User Account
#>
function Connect-PowerBIUserAccount {
    try {
        Connect-PowerBIServiceAccount
        Write-Host "Successfully authenticated to Power BI Service" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to authenticate: $_"
        return $false
    }
}

#endregion

#region Dataset Operations

<#
.SYNOPSIS
    Refresh a Power BI dataset
#>
function Invoke-PowerBIDatasetRefresh {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId,

        [Parameter(Mandatory=$false)]
        [switch]$WaitForCompletion,

        [Parameter(Mandatory=$false)]
        [int]$TimeoutMinutes = 60
    )

    try {
        Write-Host "Starting refresh for dataset $DatasetId in workspace $WorkspaceId"

        $url = "groups/$WorkspaceId/datasets/$DatasetId/refreshes"
        Invoke-PowerBIRestMethod -Url $url -Method Post -Body "{}"

        if ($WaitForCompletion) {
            Write-Host "Waiting for refresh to complete (timeout: $TimeoutMinutes minutes)..."
            $timeout = (Get-Date).AddMinutes($TimeoutMinutes)
            $completed = $false

            while ((Get-Date) -lt $timeout -and -not $completed) {
                Start-Sleep -Seconds 30

                $refreshUrl = "groups/$WorkspaceId/datasets/$DatasetId/refreshes?`$top=1"
                $refreshStatus = Invoke-PowerBIRestMethod -Url $refreshUrl -Method Get | ConvertFrom-Json

                $status = $refreshStatus.value[0].status
                Write-Host "Current status: $status"

                if ($status -eq "Completed") {
                    $completed = $true
                    Write-Host "Dataset refresh completed successfully" -ForegroundColor Green
                }
                elseif ($status -eq "Failed") {
                    $errorInfo = $refreshStatus.value[0].serviceExceptionJson | ConvertFrom-Json
                    throw "Dataset refresh failed: $($errorInfo.errorDescription)"
                }
            }

            if (-not $completed) {
                throw "Dataset refresh timed out after $TimeoutMinutes minutes"
            }
        }
        else {
            Write-Host "Dataset refresh initiated successfully" -ForegroundColor Green
        }

        return $true
    }
    catch {
        Write-Error "Failed to refresh dataset: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Get dataset refresh history
#>
function Get-PowerBIDatasetRefreshHistory {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId,

        [Parameter(Mandatory=$false)]
        [int]$Top = 10
    )

    try {
        $url = "groups/$WorkspaceId/datasets/$DatasetId/refreshes?`$top=$Top"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get | ConvertFrom-Json

        return $result.value | ForEach-Object {
            [PSCustomObject]@{
                RequestId = $_.requestId
                Status = $_.status
                StartTime = $_.startTime
                EndTime = $_.endTime
                RefreshType = $_.refreshType
            }
        }
    }
    catch {
        Write-Error "Failed to get refresh history: $_"
        return $null
    }
}

<#
.SYNOPSIS
    Update dataset parameters
#>
function Update-PowerBIDatasetParameters {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId,

        [Parameter(Mandatory=$true)]
        [hashtable]$Parameters
    )

    try {
        $updateDetails = @{
            updateDetails = @()
        }

        foreach ($param in $Parameters.GetEnumerator()) {
            $updateDetails.updateDetails += @{
                name = $param.Key
                newValue = $param.Value
            }
        }

        $body = $updateDetails | ConvertTo-Json -Depth 10
        $url = "groups/$WorkspaceId/datasets/$DatasetId/Default.UpdateParameters"

        Invoke-PowerBIRestMethod -Url $url -Method Post -Body $body

        Write-Host "Dataset parameters updated successfully" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to update dataset parameters: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Take over a dataset
#>
function Invoke-PowerBIDatasetTakeover {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId
    )

    try {
        $url = "groups/$WorkspaceId/datasets/$DatasetId/Default.TakeOver"
        Invoke-PowerBIRestMethod -Url $url -Method Post

        Write-Host "Successfully took over dataset $DatasetId" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to take over dataset: $_"
        return $false
    }
}

#endregion

#region Report Operations

<#
.SYNOPSIS
    Export Power BI report
#>
function Export-PowerBIReportFile {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$ReportId,

        [Parameter(Mandatory=$true)]
        [string]$OutputPath
    )

    try {
        $url = "groups/$WorkspaceId/reports/$ReportId/Export"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get

        [System.IO.File]::WriteAllBytes($OutputPath, $result)

        Write-Host "Report exported successfully to $OutputPath" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to export report: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Clone a Power BI report
#>
function Copy-PowerBIReport {
    param(
        [Parameter(Mandatory=$true)]
        [string]$SourceWorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$SourceReportId,

        [Parameter(Mandatory=$true)]
        [string]$TargetWorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$TargetReportName,

        [Parameter(Mandatory=$false)]
        [string]$TargetDatasetId
    )

    try {
        $body = @{
            name = $TargetReportName
            targetWorkspaceId = $TargetWorkspaceId
        }

        if ($TargetDatasetId) {
            $body.targetModelId = $TargetDatasetId
        }

        $jsonBody = $body | ConvertTo-Json
        $url = "groups/$SourceWorkspaceId/reports/$SourceReportId/Clone"

        $result = Invoke-PowerBIRestMethod -Url $url -Method Post -Body $jsonBody | ConvertFrom-Json

        Write-Host "Report cloned successfully. New report ID: $($result.id)" -ForegroundColor Green
        return $result.id
    }
    catch {
        Write-Error "Failed to clone report: $_"
        return $null
    }
}

<#
.SYNOPSIS
    Rebind report to different dataset
#>
function Update-PowerBIReportDataset {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$ReportId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId
    )

    try {
        $body = @{
            datasetId = $DatasetId
        } | ConvertTo-Json

        $url = "groups/$WorkspaceId/reports/$ReportId/Rebind"
        Invoke-PowerBIRestMethod -Url $url -Method Post -Body $body

        Write-Host "Report rebound to dataset $DatasetId successfully" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to rebind report: $_"
        return $false
    }
}

#endregion

#region Workspace Operations

<#
.SYNOPSIS
    Create a new Power BI workspace
#>
function New-PowerBIWorkspaceAdvanced {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Name,

        [Parameter(Mandatory=$false)]
        [string]$Description,

        [Parameter(Mandatory=$false)]
        [ValidateSet("Premium", "Embedded")]
        [string]$CapacityType
    )

    try {
        $body = @{
            name = $Name
        }

        if ($Description) {
            $body.description = $Description
        }

        $jsonBody = $body | ConvertTo-Json
        $result = Invoke-PowerBIRestMethod -Url "groups?workspaceV2=True" -Method Post -Body $jsonBody | ConvertFrom-Json

        Write-Host "Workspace created successfully. Workspace ID: $($result.id)" -ForegroundColor Green
        return $result.id
    }
    catch {
        Write-Error "Failed to create workspace: $_"
        return $null
    }
}

<#
.SYNOPSIS
    Add user to workspace
#>
function Add-PowerBIWorkspaceUser {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$UserEmail,

        [Parameter(Mandatory=$true)]
        [ValidateSet("Admin", "Member", "Contributor", "Viewer")]
        [string]$AccessRight
    )

    try {
        $body = @{
            identifier = $UserEmail
            groupUserAccessRight = $AccessRight
            principalType = "User"
        } | ConvertTo-Json

        $url = "groups/$WorkspaceId/users"
        Invoke-PowerBIRestMethod -Url $url -Method Post -Body $body

        Write-Host "User $UserEmail added to workspace with $AccessRight access" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to add user to workspace: $_"
        return $false
    }
}

#endregion

#region RLS Operations

<#
.SYNOPSIS
    Add user to RLS role
#>
function Add-PowerBIRLSUser {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId,

        [Parameter(Mandatory=$true)]
        [string]$RoleName,

        [Parameter(Mandatory=$true)]
        [string]$UserEmail
    )

    try {
        $body = @{
            identifier = $UserEmail
            principalType = "User"
        } | ConvertTo-Json

        $url = "groups/$WorkspaceId/datasets/$DatasetId/roles/$RoleName/users"
        Invoke-PowerBIRestMethod -Url $url -Method Post -Body $body

        Write-Host "User $UserEmail added to RLS role $RoleName" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to add user to RLS role: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Get RLS roles for a dataset
#>
function Get-PowerBIRLSRoles {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$DatasetId
    )

    try {
        $url = "groups/$WorkspaceId/datasets/$DatasetId/roles"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get | ConvertFrom-Json

        return $result.value | ForEach-Object {
            [PSCustomObject]@{
                RoleName = $_.name
                Members = (Invoke-PowerBIRestMethod -Url "groups/$WorkspaceId/datasets/$DatasetId/roles/$($_.name)/users" -Method Get | ConvertFrom-Json).value
            }
        }
    }
    catch {
        Write-Error "Failed to get RLS roles: $_"
        return $null
    }
}

#endregion

#region Deployment Pipeline Operations

<#
.SYNOPSIS
    Deploy to deployment pipeline stage
#>
function Invoke-PowerBIPipelineDeploy {
    param(
        [Parameter(Mandatory=$true)]
        [string]$PipelineId,

        [Parameter(Mandatory=$true)]
        [ValidateSet(0, 1, 2)]
        [int]$SourceStageOrder,

        [Parameter(Mandatory=$false)]
        [array]$DatasetIds,

        [Parameter(Mandatory=$false)]
        [array]$ReportIds
    )

    try {
        $body = @{
            sourceStageOrder = $SourceStageOrder
        }

        if ($DatasetIds) {
            $body.datasets = @($DatasetIds | ForEach-Object { @{ sourceId = $_ } })
        }

        if ($ReportIds) {
            $body.reports = @($ReportIds | ForEach-Object { @{ sourceId = $_ } })
        }

        $jsonBody = $body | ConvertTo-Json -Depth 10
        $url = "pipelines/$PipelineId/Deploy"

        $result = Invoke-PowerBIRestMethod -Url $url -Method Post -Body $jsonBody | ConvertFrom-Json

        Write-Host "Deployment initiated successfully. Operation ID: $($result.id)" -ForegroundColor Green
        return $result.id
    }
    catch {
        Write-Error "Failed to deploy: $_"
        return $null
    }
}

<#
.SYNOPSIS
    Get deployment pipeline operation status
#>
function Get-PowerBIPipelineOperationStatus {
    param(
        [Parameter(Mandatory=$true)]
        [string]$PipelineId,

        [Parameter(Mandatory=$true)]
        [string]$OperationId
    )

    try {
        $url = "pipelines/$PipelineId/Operations/$OperationId"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get | ConvertFrom-Json

        return [PSCustomObject]@{
            Status = $result.status
            StartTime = $result.startTime
            EndTime = $result.endTime
            PercentComplete = $result.percentComplete
        }
    }
    catch {
        Write-Error "Failed to get operation status: $_"
        return $null
    }
}

#endregion

#region Monitoring and Alerting

<#
.SYNOPSIS
    Get dataset usage metrics
#>
function Get-PowerBIDatasetUsage {
    param(
        [Parameter(Mandatory=$true)]
        [string]$DatasetId
    )

    try {
        $url = "admin/datasets/$DatasetId/users"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get | ConvertFrom-Json

        return $result.value
    }
    catch {
        Write-Error "Failed to get dataset usage: $_"
        return $null
    }
}

<#
.SYNOPSIS
    Get activity logs
#>
function Get-PowerBIActivityLog {
    param(
        [Parameter(Mandatory=$true)]
        [datetime]$StartDateTime,

        [Parameter(Mandatory=$true)]
        [datetime]$EndDateTime
    )

    try {
        $start = $StartDateTime.ToString("yyyy-MM-ddTHH:mm:ss")
        $end = $EndDateTime.ToString("yyyy-MM-ddTHH:mm:ss")

        $url = "admin/activityevents?startDateTime='$start'&endDateTime='$end'"
        $result = Invoke-PowerBIRestMethod -Url $url -Method Get | ConvertFrom-Json

        return $result.activityEventEntities
    }
    catch {
        Write-Error "Failed to get activity log: $_"
        return $null
    }
}

#endregion

#region Utility Functions

<#
.SYNOPSIS
    Export all reports from a workspace
#>
function Export-PowerBIWorkspaceReports {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$OutputDirectory
    )

    try {
        if (-not (Test-Path $OutputDirectory)) {
            New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
        }

        $reports = Get-PowerBIReport -WorkspaceId $WorkspaceId

        foreach ($report in $reports) {
            $outputPath = Join-Path $OutputDirectory "$($report.Name).pbix"
            Export-PowerBIReportFile -WorkspaceId $WorkspaceId -ReportId $report.Id -OutputPath $outputPath
            Write-Host "Exported: $($report.Name)"
        }

        Write-Host "All reports exported successfully" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to export workspace reports: $_"
        return $false
    }
}

<#
.SYNOPSIS
    Generate deployment report
#>
function New-PowerBIDeploymentReport {
    param(
        [Parameter(Mandatory=$true)]
        [string]$WorkspaceId,

        [Parameter(Mandatory=$true)]
        [string]$OutputPath
    )

    try {
        $workspace = Get-PowerBIWorkspace -Id $WorkspaceId
        $datasets = Get-PowerBIDataset -WorkspaceId $WorkspaceId
        $reports = Get-PowerBIReport -WorkspaceId $WorkspaceId

        $report = @{
            Workspace = @{
                Name = $workspace.Name
                Id = $workspace.Id
                Type = $workspace.Type
            }
            Datasets = @($datasets | ForEach-Object {
                @{
                    Name = $_.Name
                    Id = $_.Id
                    ConfiguredBy = $_.ConfiguredBy
                }
            })
            Reports = @($reports | ForEach-Object {
                @{
                    Name = $_.Name
                    Id = $_.Id
                    DatasetId = $_.DatasetId
                }
            })
            GeneratedDate = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        }

        $report | ConvertTo-Json -Depth 10 | Out-File -FilePath $OutputPath

        Write-Host "Deployment report generated: $OutputPath" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Error "Failed to generate deployment report: $_"
        return $false
    }
}

#endregion

# Export functions
Export-ModuleMember -Function *
