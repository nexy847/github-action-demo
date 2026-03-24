$metricsArgs = @(
    "--cert-dir=/tmp",
    "--secure-port=10250",
    "--kubelet-preferred-address-types=InternalIP,Hostname,InternalDNS,ExternalDNS,ExternalIP",
    "--kubelet-use-node-status-port",
    "--metric-resolution=15s",
    "--kubelet-insecure-tls"
)

$argsJson = ($metricsArgs | ConvertTo-Json -Compress)
$patchJson = @"
{
  "spec": {
    "template": {
      "spec": {
        "containers": [
          {
            "name": "metrics-server",
            "args": $argsJson
          }
        ]
      }
    }
  }
}
"@

kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
$patchFile = New-TemporaryFile
try {
    Set-Content -Path $patchFile -Value $patchJson -Encoding utf8
    kubectl patch deployment metrics-server -n kube-system --type strategic --patch-file $patchFile
} finally {
    Remove-Item $patchFile -Force -ErrorAction SilentlyContinue
}
kubectl rollout status deployment metrics-server -n kube-system --timeout=180s

for ($attempt = 1; $attempt -le 12; $attempt++) {
    $topOutput = kubectl top nodes 2>&1
    if ($LASTEXITCODE -eq 0) {
        $topOutput
        exit 0
    }

    Start-Sleep -Seconds 5
}

Write-Error "metrics-server is deployed, but Metrics API is still unavailable. Check 'kubectl logs -n kube-system deployment/metrics-server'."
