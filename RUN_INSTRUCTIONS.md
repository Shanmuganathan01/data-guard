# Running DataGuard in Docker (inside your Kali VM)

## 1. Copy this whole folder into the Kali VM
(shared folder, scp, or just re-upload the files)

## 2. Build and start everything
```
cd dataguard-docker
docker compose up --build
```
This builds 3 images and starts 3 containers on one virtual network called `dataguard-net`.
First build takes a minute or two (downloading python:3.11-slim). After that, restarts are seconds.

## 3. Check they're alive
```
docker ps
```
You should see 3 containers: dataguard-enforcer, dataguard-payment, dataguard-health, all "Up".

## 4. Open the dashboard
Open `index.html` in a browser INSIDE the Kali VM (or from Windows if your VM network is bridged
and you replace "localhost" with the VM's IP address in index.html's GUARDIAN variable).

## 5. Click the buttons / run Auto Demo
Payment attacks Patient DB -> should show BLOCKED
Health reads Patient DB -> should show ALLOWED

## 6. Verify containers can't cheat by talking directly
```
docker exec -it dataguard-payment sh
# inside the container:
curl http://enforcer:8080/health
curl http://localhost:5002        # this FAILS - proves containers are isolated,
                                   # health-service isn't even reachable from payment-service directly
exit
```
This proves the "microservices only talk through Guardian" claim, since containers can only reach
each other by name over dataguard-net, and payment-service has no route to health-service at all.

## 7. Stop everything
```
docker compose down
```

## What to say to judges
"Each service (Guardian, Payment, Health) runs in its own isolated Docker container on a private
virtual network. They can only reach each other over that network, at the addresses I've explicitly
wired -- this is the same isolation model Kubernetes uses per-pod. In production, the exact same
Dockerfiles would become Kubernetes Deployments, with a Service object and NetworkPolicy replacing
the docker-compose network."

## If Docker fails to start in a 2GB VM
- Close the Kali desktop GUI extras / unused apps first, plain `docker compose up` is much lighter
  than a Kubernetes cluster and should run at 2GB, but every bit of free RAM helps
- If a build hangs, run one service at a time: `docker compose up --build enforcer` first,
  confirm it works, then add the others
