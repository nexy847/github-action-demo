param(
    [Parameter(Mandatory = $true)]
    [string]$Image,
    [string]$Namespace = "demo",
    [string]$RegistrySecretName = "registry-credentials",
    [string]$DockerConfigPath = "$env:USERPROFILE\.docker\config.json",
    [string]$RegistryServer = "ghcr.io",
    [string]$RegistryUsername,
    [string]$RegistryPassword
)

function Get-RegistryCredential {
    param(
        [string]$Server,
        [string]$ConfigPath
    )

    if (-not (Test-Path $ConfigPath)) {
        return $null
    }

    $config = Get-Content $ConfigPath -Raw | ConvertFrom-Json

    if ($config.auths -and $config.auths.$Server -and $config.auths.$Server.auth) {
        $pair = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($config.auths.$Server.auth))
        $parts = $pair.Split(":", 2)
        return @{
            Username = $parts[0]
            Password = $parts[1]
        }
    }

    $helperName = $null
    if ($config.credHelpers -and $config.credHelpers.$Server) {
        $helperName = $config.credHelpers.$Server
    } elseif ($config.credsStore) {
        $helperName = $config.credsStore
    }

    if (-not $helperName) {
        return $null
    }

    $helperExe = "docker-credential-$helperName.exe"
    $helper = Get-Command $helperExe -ErrorAction SilentlyContinue
    if (-not $helper) {
        return $null
    }

    try {
        $credentialJson = $Server | & $helper.Source get
        if (-not $credentialJson) {
            return $null
        }

        $credential = $credentialJson | ConvertFrom-Json
        if (-not $credential.Username -or -not $credential.Secret) {
            return $null
        }

        return @{
            Username = $credential.Username
            Password = $credential.Secret
        }
    } catch {
        return $null
    }
}

kubectl create namespace $Namespace --dry-run=client -o yaml | kubectl apply -f -

$credential = $null
if ($RegistryUsername -and $RegistryPassword) {
    $credential = @{
        Username = $RegistryUsername
        Password = $RegistryPassword
    }
} else {
    $credential = Get-RegistryCredential -Server $RegistryServer -ConfigPath $DockerConfigPath
}

if ($credential) {
    kubectl create secret docker-registry $RegistrySecretName `
        --namespace $Namespace `
        --docker-server=$RegistryServer `
        --docker-username=$($credential.Username) `
        --docker-password=$($credential.Password) `
        --dry-run=client -o yaml | kubectl apply -f -
} else {
    Write-Warning "Registry credentials were not found. If the image is private, run 'docker login $RegistryServer' or pass -RegistryUsername / -RegistryPassword."
}

$appManifest = (Get-Content "k8s/app.yaml" -Raw).Replace("ghcr.io/placeholder/github-action-demo:latest", $Image)
$appManifest | kubectl apply -f -
kubectl apply -f k8s/nginx.yaml
kubectl rollout status deployment/demo-app -n $Namespace
kubectl rollout status deployment/nginx-proxy -n $Namespace
kubectl get pods -n $Namespace
kubectl get svc -n $Namespace
