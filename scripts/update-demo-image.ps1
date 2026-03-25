param(
    [Parameter(Mandatory = $true)]
    [string]$Image,
    [string]$Namespace = "demo",
    [string]$Deployment = "demo-app"
)

$currentImage = kubectl get deployment $Deployment -n $Namespace -o jsonpath="{.spec.template.spec.containers[0].image}"

if ($currentImage -eq $Image) {
    kubectl rollout restart deployment/$Deployment -n $Namespace
} else {
    kubectl set image deployment/$Deployment $Deployment=$Image -n $Namespace
}

kubectl rollout status deployment/$Deployment -n $Namespace
kubectl get deployment $Deployment -n $Namespace -o wide
kubectl get pods -n $Namespace -l "app=$Deployment" -o custom-columns=NAME:.metadata.name,IMAGE:.spec.containers[0].image,IMAGEID:.status.containerStatuses[0].imageID
