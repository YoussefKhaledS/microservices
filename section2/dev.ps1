<#
.SYNOPSIS
  Build the microservice images with Jib and (re)start them with Docker Compose.

.EXAMPLE
  .\dev.ps1                      # build all services, then start/refresh them
  .\dev.ps1 accounts cards       # build only accounts and cards, then start/refresh
  .\dev.ps1 configserver          # rebuild only the config server
  .\dev.ps1 -NoBuild             # just start the containers with the images you already have
  .\dev.ps1 -BuildOnly loans     # build loans image, don't touch containers
  .\dev.ps1 -Down                # stop and remove all containers
  .\dev.ps1 -Logs accounts       # follow the logs of accounts (Ctrl+C to exit)
  .\dev.ps1 -Profile qa          # build all, then start with the qa Spring profile
  .\dev.ps1 -NoBuild -Profile prod   # switch the running containers to prod, no rebuild
  .\dev.ps1 -Sync                # only sync the local branch with GitHub, nothing else

  Every run first syncs the local git branch with commits Claude pushed to GitHub
  (fetch + move the branch, files on disk untouched). Skip it with -NoSync.
#>
param(
    [ValidateSet("configserver", "eurekaserver", "accounts", "loans", "cards")]
    [string[]]$Services = @("configserver", "eurekaserver", "accounts", "loans", "cards"),
    [switch]$NoBuild,
    [switch]$BuildOnly,
    [switch]$Down,
    [switch]$Logs,
    [switch]$Sync,
    [switch]$NoSync,
    [Alias("Profile")]
    [ValidateSet("default", "qa", "prod")]
    [string]$SpringProfile = "default"
)

$Root        = $PSScriptRoot
$ComposeFile = Join-Path $Root "docker-compose\docker-compose.yml"
$BaseImage   = "eclipse-temurin:25-jre"
$Jdk         = Join-Path $env:USERPROFILE ".jdks\openjdk-25"

function Invoke-Compose { docker compose -f $ComposeFile @args }

# Claude commits and pushes from a copy of the repo whose files are the same as the ones
# already on this disk. A plain "git pull" then refuses ("local changes would be overwritten"),
# so instead: fetch, and if GitHub is simply ahead of us, move the branch to it with a
# mixed reset, which changes git's pointer and index only, never the files on disk.
function Sync-Repo {
    $branch = git -C $Root rev-parse --abbrev-ref HEAD
    git -C $Root fetch -q origin $branch 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Could not reach GitHub - skipping git sync" -ForegroundColor Yellow
        return
    }
    $local  = git -C $Root rev-parse HEAD
    $remote = git -C $Root rev-parse "origin/$branch"
    if ($local -eq $remote) { return }

    git -C $Root merge-base --is-ancestor HEAD "origin/$branch"
    if ($LASTEXITCODE -eq 0) {
        git -C $Root reset -q "origin/$branch"
        Write-Host "Git: synced '$branch' with GitHub ($($remote.Substring(0,7))) - files on disk untouched" -ForegroundColor Green
    } else {
        Write-Host "Git: '$branch' has local commits that are not on GitHub - not syncing, push them first" -ForegroundColor Yellow
    }
}

if (-not $NoSync) { Sync-Repo }
if ($Sync) { exit 0 }

if ($Down) { Invoke-Compose down; exit $LASTEXITCODE }
if ($Logs) { Invoke-Compose logs -f @Services; exit $LASTEXITCODE }

# Docker must be running
docker info *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Docker is not running. Start Docker Desktop and wait for 'Engine running'." -ForegroundColor Red
    exit 1
}

if (-not $NoBuild) {
    # Spring Boot 4 needs Java 17+; your default JAVA_HOME is Java 8, so use JDK 25 for this script only
    if (Test-Path $Jdk) {
        $env:JAVA_HOME = $Jdk
        $env:Path = "$Jdk\bin;$env:Path"
    } else {
        Write-Host "JDK 25 not found at $Jdk - using JAVA_HOME=$env:JAVA_HOME" -ForegroundColor Yellow
    }

    # Jib can't use Docker Desktop's browser-login token, so pull the base image with docker
    # and let Jib read it from the local daemon (docker://...) instead of Docker Hub
    docker image inspect $BaseImage *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Pulling base image $BaseImage ..." -ForegroundColor Cyan
        docker pull $BaseImage
        if ($LASTEXITCODE -ne 0) { exit 1 }
    }

    foreach ($svc in $Services) {
        Write-Host "`n=== Building $svc ===" -ForegroundColor Cyan
        Push-Location (Join-Path $Root $svc)
        & .\mvnw.cmd -q compile jib:dockerBuild "-Djib.from.image=docker://$BaseImage"
        $code = $LASTEXITCODE
        Pop-Location
        if ($code -ne 0) {
            Write-Host "Build of $svc failed - stopping here." -ForegroundColor Red
            exit $code
        }
        Write-Host "Built youssef0010/microservice:$svc" -ForegroundColor Green
    }

    # Each rebuild leaves the previous image behind untagged ("<none>"); clean those up
    docker image prune -f *> $null
}

if ($BuildOnly) { exit 0 }

# The Spring profile is runtime config, not part of the image: docker-compose.yml passes
# this variable to the containers as SPRING_PROFILES_ACTIVE
$env:SPRING_PROFILES_ACTIVE = $SpringProfile

Write-Host "`n=== Starting containers (profile: $SpringProfile) ===" -ForegroundColor Cyan
# Compose recreates only the containers whose image changed
Invoke-Compose up -d
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ""
Invoke-Compose ps
Write-Host "`nconfigserver: http://localhost:8071   eureka: http://localhost:8070   accounts: http://localhost:8081   loans: http://localhost:8090   cards: http://localhost:9000" -ForegroundColor Green
Write-Host "MySQL: accountsdb localhost:3306   loansdb localhost:3307   cardsdb localhost:3308   (root / root)" -ForegroundColor Green
