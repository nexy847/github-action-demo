param(
    [Parameter(Mandatory = $true)]
    [string]$Image,
    [string]$Namespace = "demo"
)

kubectl set image deployment/demo-app demo-app=$Image -n $Namespace
kubectl rollout status deployment/demo-app -n $Namespace
kubectl get deployment demo-app -n $Namespace -o wide
