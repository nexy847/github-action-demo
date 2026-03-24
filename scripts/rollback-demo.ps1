param(
    [string]$Namespace = "demo",
    [string]$Deployment = "demo-app",
    [string]$Image
)

if (-not $Image) {
    $pods = kubectl get pods -n $Namespace -l "app=$Deployment" -o json | ConvertFrom-Json
    $healthyPod = $pods.items |
        Where-Object {
            $_.status.phase -eq "Running" -and
            $_.status.containerStatuses -and
            (($_.status.containerStatuses | Where-Object { $_.ready -eq $true }).Count -gt 0)
        } |
        Select-Object -First 1

    if ($healthyPod) {
        $Image = $healthyPod.spec.containers[0].image
    } else {
        $replicaSets = kubectl get rs -n $Namespace -l "app=$Deployment" -o json | ConvertFrom-Json
        $fallbackReplicaSet = $replicaSets.items |
            Where-Object { $_.status.readyReplicas -gt 0 } |
            Sort-Object { [int]$_.metadata.annotations."deployment.kubernetes.io/revision" } -Descending |
            Select-Object -First 1

        if ($fallbackReplicaSet) {
            $Image = $fallbackReplicaSet.spec.template.spec.containers[0].image
        }
    }
}

if (-not $Image) {
    Write-Error "No healthy rollback target was found. Pass -Image explicitly."
    exit 1
}

kubectl set image deployment/$Deployment $Deployment=$Image -n $Namespace
kubectl rollout status deployment/$Deployment -n $Namespace
kubectl get deployment $Deployment -n $Namespace -o wide
