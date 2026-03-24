pipeline {
    agent any

    parameters {
        string(name: "IMAGE_REPO", defaultValue: "ghcr.io/nexy847/github-action-demo", description: "Container registry repository")
    }

    environment {
        IMAGE_TAG = "${BUILD_NUMBER}"
        NAMESPACE = "demo"
    }

    stages {
        stage("Checkout") {
            steps {
                checkout scm
            }
        }

        stage("Build") {
            steps {
                sh "mvn -B clean verify"
            }
        }

        stage("Docker Build And Push") {
            steps {
                withCredentials([usernamePassword(credentialsId: "ghcr-creds", usernameVariable: "REGISTRY_USER", passwordVariable: "REGISTRY_TOKEN")]) {
                    sh "echo ${REGISTRY_TOKEN} | docker login ghcr.io -u ${REGISTRY_USER} --password-stdin"
                    sh "docker build -t ${params.IMAGE_REPO}:${IMAGE_TAG} -t ${params.IMAGE_REPO}:latest ."
                    sh "docker push ${params.IMAGE_REPO}:${IMAGE_TAG}"
                    sh "docker push ${params.IMAGE_REPO}:latest"
                }
            }
        }

        stage("Deploy To Kubernetes") {
            steps {
                withCredentials([usernamePassword(credentialsId: "ghcr-creds", usernameVariable: "REGISTRY_USER", passwordVariable: "REGISTRY_TOKEN")]) {
                    sh """
                        kubectl create namespace ${NAMESPACE} --dry-run=client -o yaml | kubectl apply -f -
                        kubectl create secret docker-registry registry-credentials \
                          --namespace ${NAMESPACE} \
                          --docker-server=ghcr.io \
                          --docker-username=${REGISTRY_USER} \
                          --docker-password=${REGISTRY_TOKEN} \
                          --dry-run=client -o yaml | kubectl apply -f -
                        sed 's#ghcr.io/placeholder/github-action-demo:latest#${params.IMAGE_REPO}:${IMAGE_TAG}#g' k8s/app.yaml | kubectl apply -f -
                        kubectl apply -f k8s/nginx.yaml
                    """
                }
                sh "kubectl rollout status deployment/demo-app -n ${NAMESPACE}"
                sh "kubectl rollout status deployment/nginx-proxy -n ${NAMESPACE}"
            }
        }
    }
}
