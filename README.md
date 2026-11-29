# ClassifiedAds

A classified ads web app: users can register, post listings with a category, price and location, message sellers and leave reviews.

I built it as a hands-on DevOps project. I wanted to go beyond simple tutorials and take a real app with several services (frontend, backend, database) the whole way: containers, CI/CD and deployment to Kubernetes with persistent storage, health checks and resource limits.

## Architecture


Browser
   │  http://<node-ip>:30080
   ▼
Service frontend (NodePort 30080)
   ▼
Pod: nginx ── serves index.html, script.js, style.css
   │  /api/*  → proxy_pass
   ▼
Service backend (ClusterIP :5000)
   ▼
Pod: Flask (Python)
   │  postgresql://...@db:5432
   ▼
Service db (ClusterIP :5432)
   ▼
Pod: PostgreSQL 16 ── PVC db-pvc → PV db-pv

Only the frontend is reachable from outside the cluster. The backend and the database use ClusterIP services. The browser never talks to the backend directly: nginx proxies /api/* to backend:5000.

## Tech stack

- Python / Flask – backend REST API
- nginx – serves the frontend and proxies /api to the backend
- PostgreSQL 16 – database
- Docker – each service runs in its own container
- Docker Compose – run the whole app locally with one command
- GitHub Actions – on every push: run tests, build images, push them to Docker Hub
- Docker Hub – image registry
- Kubernetes (Minikube) – runs the app with health checks, resource limits and persistent storage
- Bash – check.sh, a small health check for the cluster

## Run locally with Docker Compose


Bash
git clone https://github.com/HillBobby5563/ClassifiedAds.git
cd ClassifiedAds
docker compose up -d

Open http://localhost:8084

-d runs the containers in the background. To rebuild after code changes: docker compose up -d --build.

Logs: docker compose logs -f backend
Stop: docker compose down

## Run on Kubernetes (Minikube)


Bash
minikube start --driver=docker --cni=bridge

# ConfigMap and Secret are not in Git, create them first
kubectl create configmap db-configmap \
  --from-literal=POSTGRES_DB=classifieds \
  --from-literal=POSTGRES_USER=postgres
kubectl create secret generic db-secret \
  --from-literal=POSTGRES_PASSWORD=<your_password>

kubectl apply -f k8s/
kubectl get pods

Open the site: minikube service frontend --url

What's in the manifests:
- Probes. Readiness checks the backend through the database (/api/listings), so traffic stops when the DB is down. Liveness only checks that port 5000 is open, so the backend is not restarted because of the DB.
- Resources. The DB is Guaranteed (requests = limits), so it is the last pod to be evicted. Backend and frontend are Burstable.
- Storage. PostgreSQL data lives on a PersistentVolume, so it survives pod restarts.

Add test data:

Bash
URL=$(minikube service frontend --url)
curl -X POST $URL/api/users -H "Content-Type: application/json" \
  -d '{"username":"nurse_anna","email":"anna@example.com","password":"test1234"}'
curl -X POST $URL/api/listings -H "Content-Type: application/json" \
  -d '{"title":"Stethoscope","description":"Almost new","category":"Electronics","price":45,"location":"Wuerzburg","seller_id":1}'

## CI/CD

GitHub Actions runs on every push and pull request. Three jobs:

1. validate-k8s – checks the YAML syntax and validates the Kubernetes manifests
2. test-backend – starts PostgreSQL 16 as a service container, waits until it's ready (pg_isready), installs dependencies and runs pytest
3. build-and-push – runs only if the tests pass (needs: test-backend), builds the backend and frontend images and pushes them to Docker Hub

So broken code never ends up as an image on Docker Hub.

## Health check

check.sh checks that every deployment has at least one ready pod and that the site answers on /api/listings. It exits with code 1 if something is wrong, so it can be used in CI or a cron job.


Bash
./check.sh

## What I learned

- Docker build couldn't find my files. COPY pointed to files that were not where Docker looked for them. Paths in COPY are relative to the build context, not to "where I think I am". Now with any path in a config I first ask: relative to what?
- My health check said "OK" for a backend that didn't exist. I scaled the backend to 0 to test check.sh, and it still printed backend OK. kubectl rollout status only checks that the deployment reached the desired state, and "0 replicas" was the desired state. I switched to checking .status.readyReplicas. Lesson: break things on purpose to test your checks.
- Liveness probe restarted a healthy backend. At first liveness called /api/categories. That endpoint needs the database, so when I stopped the DB, it returned 500 and Kubernetes kept restarting the backend. The backend was fine, the DB was down. I changed liveness to a TCP check on port 5000 and kept the DB check in readiness. Lesson: liveness should only check the container itself.

## Next steps

- Ingress instead of NodePort
- gunicorn instead of the Flask dev server
- Monitoring with Prometheus and Grafana
- Create the infrastructure with Terraform
