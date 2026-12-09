# CEG3120 - Course Work

## Repo Contents
* **`.github/workflows/`** — GitHub Actions workflowthat builds and pushes Docker images to DockerHub on git tag pushes.
* **`web-content/`** — web app files and `Dockerfile` used to build the Apache container image.
* **`deployment/`** — Continuous deployment configuration files for the AWS EC2 server:
  * [`refresh.sh`](./CD/deployment/refresh.sh) — Bash script that stops/removes the old container, pulls `loosegoose38/project6:latest`, and starts the new container.
  * [`hooks.json`](./CD/deployment/hooks.json) — `X-Hub-Signature-256` and `workflow_run` trigger rules.
  * [`webhook.service`](./CD/deployment/webhook.service) — `systemd` unit file to run the webhook listener automatically on boot.
* **`images/`** — Images for the Testing and Proofs section of the project

## Documentation
* **[CI Guide](./CI/README.md)** - covers step taken to containerize the web app with Docker.
* **[CD Guide](./CD/README.md)** - covers how to deploy the AWS EC2 and automate container refreshes
