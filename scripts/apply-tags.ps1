<#
.SYNOPSIS
    Applies the mandatory tagging schema to existing resources in a Resource Group.
.DESCRIPTION
    Scans resources inside a specified Resource Group. For each resource, it merges a set of 
    default compliance tags for any missing mandatory tags, ensuring compliance with the governance policy.
.PARAMETER ResourceGroupName
    The name of the Resource Group containing resources to tag.
.PARAMETER Environment
    Default tag value for Environment (default: 'Dev').
.PARAMETER Owner
    Default tag value for Owner (default: 'admin@company.com').
.PARAMETER CostCenter
    Default tag value for CostCenter (default: 'CC-1001').
.PARAMETER Application
    Default tag value for Application (default: 'LegacyApp').
.PARAMETER DataClassification
    Default tag value for DataClassification (default: 'Internal').
.EXAMPLE
    .\apply-tags.ps1 -ResourceGroupName "rg-governance-demo" -Owner "dev-team@company.com"
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroupName,

    [ValidateSet("Prod", "Stage", "Dev", "Test")]
    [string]$Environment = "Dev",

    [string]$Owner = "admin@company.com",

    [string]$CostCenter = "CC-1001",

    [string]$Application = "LegacyApp",

    [ValidateSet("Public", "Internal", "Confidential", "Restricted")]
    [string]$DataClassification = "Internal"
)

# Ensure logged in
$context = Get-AzContext
if ($null -eq $context) {
    Write-Error "Not logged in to Azure. Please run 'Connect-AzAccount' first."
    exit 1
}

# Verify resource group
$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if ($null -eq $rg) {
    Write-Error "Resource Group '$ResourceGroupName' not found."
    exit 1
}

Write-Host "Fetching resources in Resource Group '$ResourceGroupName'..." -ForegroundColor Cyan
$resources = Get-AzResource -ResourceGroupName $ResourceGroupName

if ($resources.Count -eq 0) {
    Write-Host "No resources found in Resource Group '$ResourceGroupName'." -ForegroundColor Yellow
    exit 0
}

Write-Host "Found $($resources.Count) resource(s). Checking compliance and applying tags..." -ForegroundColor Cyan

$defaultTags = @{
    Environment        = $Environment
    Owner              = $Owner
    CostCenter         = $CostCenter
    Application        = $Application
    DataClassification = $DataClassification
}

foreach ($resource in $resources) {
    Write-Host "--------------------------------------------------" -ForegroundColor Gray
    Write-Host "Resource: $($resource.Name) [$($resource.ResourceType)]" -ForegroundColor White
    
    # Get current tags
    $currentTags = $resource.Tags
    if ($null -eq $currentTags) {
        $currentTags = @{}
    }
    
    Write-Host "Current Tags: $($currentTags.Keys.Count) tag(s) found." -ForegroundColor Gray
    foreach ($key in $currentTags.Keys) {
        Write-Host "  $key = $($currentTags[$key])" -ForegroundColor DarkGray
    }

    # Identify missing or invalid mandatory tags
    $tagsToApply = @{}
    $needsUpdate = $false

    foreach ($tagKey in $defaultTags.Keys) {
        if (-not $currentTags.ContainsKey($tagKey)) {
            Write-Host "  [Missing Tag] Adding default '$tagKey' = '$($defaultTags[$tagKey])'" -ForegroundColor Yellow
            $tagsToApply[$tagKey] = $defaultTags[$tagKey]
            $needsUpdate = $true
        }
    }

    if ($needsUpdate) {
        Write-Host "  Updating tags for resource..." -ForegroundColor Cyan
        # Perform merge operation
        $result = Update-AzTag -ResourceId $resource.ResourceId -Tag $tagsToApply -Operation Merge -ErrorAction SilentlyContinue
        if ($?) {
            Write-Host "  Tags updated successfully!" -ForegroundColor Green
        } else {
            Write-Warning "  Failed to update tags. Make sure your account has 'Contributor' or 'Tag Contributor' permissions on this resource."
        }
    } else {
        Write-Host "  Resource is already compliant with mandatory tag presence rules." -ForegroundColor Green
    }
}

Write-Host "--------------------------------------------------" -ForegroundColor Gray
Write-Host "Tagging process completed." -ForegroundColor Green
