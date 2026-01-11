# github-selfhosted-agents-on-aks

This repository explains how to deploy **GitHub Self-Hosted Runners on Azure AKS** using Docker and Kubernetes.

The runners will auto-register to GitHub and can be used in GitHub Actions workflows.

---

# Prerequisites (DO NOT SKIP)

## Azure Side
1. Azure Subscription
2. AKS Cluster created (ARM64 or AMD64 – must be known)
3. `kubectl` configured
4. Azure Container Registry (ACR)
5. AKS attached to ACR  


## GitHub Side
1. GitHub Account / Organization
2. GitHub Repository
3. Permission to manage Actions runners
4. Personal Access Token (PAT)

---

# Step 1: Create GitHub Personal Access Token (MOST IMPORTANT)

1. GitHub → **Settings**
2. **Developer settings**
3. **Personal access tokens**
4. Generate new token (Classic)

### Required scopes (Repo-level runner)
- `repo`
- `workflow`

### Required scopes (Org-level runner)
- `admin:org`
- `repo`
- `workflow`

> Token expires based on what you choose.  
> Recommended: **7–30 days** for testing.

<img width="1349" height="613" alt="image" src="https://github.com/user-attachments/assets/5e716fc1-04fd-41b1-b32f-95f086f030fb" />


---

# Step 2: Decide Runner Scope (IMPORTANT)

Choose **ONE**:

### Option 1: Repository-level Runner (Recommended)
- Runner is available only to **one repository**
- URL format: __https://github.com/<OWNER>/<REPO>__


### Option 2: Organization-level Runner
- Runner is shared across repos
- URL format: __https://github.com/<ORG>__


**Note down these details**:
- `GITHUB_URL`
- `GITHUB_TOKEN`

<img width="1366" height="672" alt="image" src="https://github.com/user-attachments/assets/16cb8463-c074-4e09-91d4-6f460179e8b0" />

---

# Step 3: Create GitHub Runner Docker Image

__Architecture matters!__
- ARM64 AKS → use **linux-arm64**
- AMD64 AKS → use **linux-x64**

## Dockerfile (ARM64 Example)

```dockerfile
FROM ubuntu:20.04

ENV DEBIAN_FRONTEND=noninteractive
ENV RUNNER_HOME=/home/github/actions-runner

RUN apt-get update && \
    apt-get install -y \
    curl \
    git \
    jq \
    ca-certificates \
    unzip \
    iputils-ping \
    libicu66 \
    dos2unix \
    && rm -rf /var/lib/apt/lists/*

# Create non-root runner user
RUN useradd -m -d /home/github -s /bin/bash github

WORKDIR /home/github

RUN curl -L -o actions-runner.tar.gz \
    https://github.com/actions/runner/releases/download/v2.316.1/actions-runner-linux-arm64-2.316.1.tar.gz && \
    tar xzf actions-runner.tar.gz && \
    rm actions-runner.tar.gz

# Install runner dependencies
RUN ./bin/installdependencies.sh

# Copy scripts
COPY config.sh run.sh env.sh ./

RUN dos2unix config.sh run.sh env.sh && \
    chmod +x config.sh run.sh env.sh && \
    chown -R github:github /home/github

USER github

ENTRYPOINT ["./run.sh"]
```

## Build & Push Image
docker buildx build --platform=linux/arm64 -t <acr-name>.azurecr.io/github-runner:v1 --push .

# Step 4: Create Kubernetes Namespace

kubectl create namespace github-runners

## Step 5: Create Kubernetes Secrets (VERY IMPORTANT)

__Create secret with GitHub runner details__

```
kubectl create secret generic github-runner-secret \
  -n github-runners \
  --from-literal=GITHUB_URL=https://github.com/<OWNER>/<REPO> \
  --from-literal=GITHUB_TOKEN=<YOUR_PAT>
```

__Create secret with ACR details to pull the image__

```
kubectl create secret docker-registry acrsecret \
  --docker-server=test1233.azurecr.io \
  --docker-username=<username> \
  --docker-password=<password> \
  --docker-email=<email> -n namespace
```
# Step 6: Deploy GitHub Runner to AKS
## Deployment File (deployment.yml)

```
apiVersion: apps/v1
kind: Deployment
metadata:
  name: github-runner
  namespace: github-runners
spec:
  replicas: 2
  selector:
    matchLabels:
      app: github-runner
  template:
    metadata:
      labels:
        app: github-runner
    spec:
      imagePullSecrets:
        - name: acrsecret
      containers:
      - name: runner
        image: test1233.azurecr.io/github-runner:v2
        env:
        - name: RUNNER_NAME
          valueFrom:
            fieldRef:
              fieldPath: metadata.name
        - name: RUNNER_WORKDIR
          value: "_work"
        - name: GITHUB_URL
          valueFrom:
            secretKeyRef:
              name: github-runner-secret
              key: GITHUB_URL
        - name: GITHUB_TOKEN
          valueFrom:
            secretKeyRef:
              name: github-runner-secret
              key: GITHUB_TOKEN
        command: ["/bin/bash", "-c"]
        args:
          - |
            ./config.sh \
              --url $GITHUB_URL \
              --token $GITHUB_TOKEN \
              --unattended \
              --replace \
              --name $RUNNER_NAME \
              --labels aks,self-hosted,linux \
            && ./run.sh
```
## Apply Deployment

``` kubectl apply -f deployment.yml ```

# Step 7: Verify Runner Registration

``` 
kubectl get pods -n github-runners
kubectl logs <pod-name> -n github-runners
```
<img width="884" height="596" alt="image" src="https://github.com/user-attachments/assets/68296eb6-b531-4960-ad0a-bb40051bbc91" />

__Expected output:__
Runner successfully registered
Listening for Jobs

__GitHub UI:__

Repo → __Settings__

__Actions → Runners__

__Runner status should be Online__

<img width="1348" height="516" alt="image" src="https://github.com/user-attachments/assets/d5aaf1ad-b5f5-49e5-8c43-bdc387be8305" />


# Step 8: Use Runner in GitHub Actions Workflow

Sample _workflow.yml:_
```
name: AKS Self Hosted Runner Test

on: [push]

jobs:
  test:
    runs-on: [self-hosted, aks, linux] ## tags of your agents take from Step7
    steps:
      - name: Checkout Code
        uses: actions/checkout@v4

      - name: Validate Runner
        run: |
          echo "Running on AKS self-hosted runner"
          hostname
          whoami
```
## Workflow output
<img width="1335" height="606" alt="image" src="https://github.com/user-attachments/assets/482f568b-723c-46f4-a0d7-618d8fad6df0" />


