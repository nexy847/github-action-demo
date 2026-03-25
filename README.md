# github-action-demo

这是一个最小 Spring Boot 3.2.6 + JDK 17 的 Hello World 项目，但仓库里已经补齐了你要的五个配套能力：

1. Kubernetes 部署、基础扩缩容和版本回滚
2. GitHub Actions 自动构建
3. Docker 部署 Jenkins 和简单流水线
4. Nginx 统一入口反向代理
5. Prometheus + Grafana 监控

## 目录说明

- `src/main/java`：Spring Boot 代码
- `Dockerfile`：应用镜像构建
- `.github/workflows/ci.yml`：GitHub Actions 工作流
- `Jenkinsfile`：Jenkins 简单流水线
- `k8s/app.yaml`：应用部署、Service、HPA
- `k8s/nginx.yaml`：Nginx 代理
- `k8s/monitoring.yaml`：Prometheus、Grafana、Node Exporter
- `ops/jenkins`：本地 Docker Jenkins 参考部署

## 一、先本地构建应用

```powershell
mvn clean verify
docker build -t demo-app:local .
```

## 二、部署到 Docker Desktop Kubernetes

先把应用镜像推到一个 Kubernetes 能拉到的仓库。最省事的做法是直接用 GHCR，因为 GitHub Actions 和 Jenkins 也都能复用这个地址。

例如：

```powershell
docker tag demo-app:local ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
docker push ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
```

如果你的 GHCR 包是私有的，先确保本机已经登录过：

```powershell
docker login ghcr.io
```

然后直接用脚本部署：

```powershell
.\scripts\deploy-demo.ps1 -Image ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
```

这个脚本会额外做两件事：

- 自动从 Docker Desktop credential helper 或本地 Docker 配置创建 `imagePullSecret`
- 按你传入的镜像直接生成 Deployment，避免先部署占位镜像再回滚

如果脚本还是提示找不到凭证，可以显式传：

```powershell
.\scripts\deploy-demo.ps1 `
  -Image ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest `
  -RegistryUsername <你的 GitHub 用户名> `
  -RegistryPassword <你的 GHCR Token>
```

访问入口：

- 应用统一入口：[http://localhost/hello](http://localhost/hello)

说明：

- Spring Boot 实际运行在 `demo-app` Deployment 里
- `nginx-proxy` 是统一入口，负责请求转发
- Pod 之间的负载由 Kubernetes Service 完成
- Nginx 里已经加了基础限流和连接限制
- 如果要做 IP 白名单，可以改 `k8s/nginx.yaml` 里的 `allow` / `deny`
- 你当前 Docker Desktop 集群不能直接使用 `docker build` 产生的裸本地镜像，所以需要镜像仓库或者额外导入镜像
- 如果 GHCR 是私有包，Kubernetes 侧必须有拉取密钥
- 在你当前这套 Docker Desktop Windows 环境里，`LoadBalancer` 服务会直接映射到 `localhost:80`，而 `NodePort 30080` 实际不可达

## 三、Kubernetes 扩缩容和回滚

### 1. 基础扩容

手动扩容：

```powershell
kubectl scale deployment demo-app -n demo --replicas=3
```

### 2. 自动扩缩容

仓库里已经准备了 HPA，但你当前 Docker Desktop 集群没有 `metrics-server`，所以现在直接看不到 HPA 生效。

仓库里带了安装脚本，直接执行：

```powershell
.\scripts\install-metrics-server.ps1
```

这个脚本已经针对 Docker Desktop Kubernetes 做了兼容，会给 `metrics-server` 补上 `--kubelet-insecure-tls`。

安装完成后再查看：

```powershell
kubectl get hpa -n demo
kubectl top pods -n demo
```

### 3. 版本更新和回滚

更新镜像：

```powershell
.\scripts\update-demo-image.ps1 -Image ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
```

如果你继续复用 `latest` 这种同标签，脚本会自动执行 `rollout restart`，强制 Pod 重新拉取镜像。
更稳的做法是每次发布都用唯一 tag，比如构建号、时间戳或 Git commit。

查看历史：

```powershell
kubectl rollout history deployment/demo-app -n demo
```

回滚：

```powershell
.\scripts\rollback-demo.ps1
```

这个脚本会优先回退到当前健康 Pod 正在运行的镜像，不再直接执行 `kubectl rollout undo`。

## 四、GitHub Actions 自动化构建

工作流文件在 `.github/workflows/ci.yml`，行为如下：

- `push` 到 `main` 或 `master` 时执行
- `pull_request` 时做 Maven 构建和测试
- 非 PR 场景会把镜像推送到 GHCR

如果你要真正推送镜像：

1. 把仓库放到 GitHub
2. 默认分支设成 `main` 或 `master`
3. 确认仓库包权限允许推送到 GHCR

推送后镜像地址会类似：

```text
ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
```

部署到 K8s 时，把 `k8s/app.yaml` 里的镜像名改成这个地址即可。

## 五、Docker Jenkins 和简单流水线

如果你已经有 Jenkins 容器，可以直接复用仓库根目录的 `Jenkinsfile`。

如果你想按这个仓库自带的方式起一个参考 Jenkins：

```powershell
cd ops\jenkins
docker compose up -d --build
```

访问地址：

- Jenkins：[http://localhost:8081](http://localhost:8081)

这个 Jenkins 镜像已经额外安装了：

- Maven
- Docker CLI
- kubectl v1.31.4

`Jenkinsfile` 的流程很简单：

1. 拉代码
2. `mvn clean verify`
3. 构建并推送镜像到 GHCR
4. `kubectl apply`
5. 更新 Deployment 镜像
6. `kubectl rollout status`

要让 Jenkins 真正能部署 K8s，需要保证容器里能访问：

- Docker Socket
- `~/.kube/config`
- 一个 Jenkins 凭据：`ghcr-creds`

`ops/jenkins/docker-compose.yml` 已经按这个思路挂载了。

Jenkins 参数说明：

- `IMAGE_REPO`：默认是 `ghcr.io/your-github-user/github-action-demo`
- `ghcr-creds`：建议用 GitHub 用户名 + Personal Access Token

## 六、Nginx 统一入口

Nginx 清单在 `k8s/nginx.yaml`。它完成的事情是：

- 暴露统一入口 `localhost`
- 只转发业务需要的 `/hello`
- 暴露健康检查 `/actuator/health`
- 做基础限流
- 做并发连接限制

这部分适合你后面继续扩展成：

- `/api/` 转业务服务
- `/admin/` 做白名单控制
- 不同路径转不同服务

## 七、Prometheus + Grafana 监控

部署：

```powershell
kubectl apply -f k8s/monitoring.yaml
```

访问地址：

- Prometheus：[http://localhost:30090](http://localhost:30090)
- Grafana：[http://localhost:30300](http://localhost:30300)

Grafana 默认账号：

```text
admin / admin123
```

当前监控内容：

- Spring Boot 应用指标：`/actuator/prometheus`
- JVM / 进程 / HTTP 请求指标
- 节点系统资源：Node Exporter
- Prometheus 自身状态

数据库监控说明：

- 你现在这个项目没有数据库，所以仓库没有强行加 MySQL 或 PostgreSQL
- 我已经在 `k8s/monitoring.yaml` 里给出了数据库 exporter 的预留位置
- 你后续如果接入 MySQL，就再部署 `mysql-exporter`；如果接 PostgreSQL，就部署 `postgres-exporter`

## 八、推荐你实际落地的顺序

1. 先确认应用镜像能在本地 `docker build` 成功
2. 再把镜像推到 GHCR
3. 用 `scripts/deploy-demo.ps1` 部署 `k8s/app.yaml` 和 `k8s/nginx.yaml`
4. 补装 `metrics-server`，验证 HPA
5. 部署 `k8s/monitoring.yaml`
6. 最后接 GitHub Actions 和 Jenkins

## 九、当前这套方案的真实边界

- HPA 依赖 `metrics-server`，你当前集群还没装
- 数据库监控需要等你真的接入数据库后再开 exporter
- Docker Desktop Kubernetes 在你当前这套配置下不能直接复用裸本地镜像，部署时应优先走镜像仓库
- 现在是单体 hello world，所以 Nginx 只是统一入口，不是多服务网关

但对你现在这个演示项目来说，这套结构已经够用了，而且后面能自然扩展。

## 十、常见故障排查

### 1. `docker push ghcr.io/...` 报 `Get "https://ghcr.io/v2/": EOF`

这通常不是代码问题，而是 Docker Desktop 继承了 Windows 系统代理，导致 Docker daemon 通过代理访问 GHCR 失败。

如果你在 Windows 里开了代理，比如：

```text
127.0.0.1:7890
```

优先这样处理：

1. 关闭 Windows 系统代理，或者在 Docker Desktop 的 `Settings -> Resources -> Proxies` 里改成不使用系统代理
2. 重启 Docker Desktop
3. 重新登录 GHCR

```powershell
docker logout ghcr.io
echo "<新的token>" | docker login ghcr.io -u <你的 GitHub 用户名> --password-stdin
```

4. 再重试：

```powershell
docker push ghcr.io/<你的 GitHub 用户名>/github-action-demo:latest
```

如果 `Invoke-WebRequest https://ghcr.io/v2/` 返回 `401 Unauthorized`，但 `docker pull/push` 仍然报 `EOF`，基本就可以判断是 Docker daemon 代理层的问题。
