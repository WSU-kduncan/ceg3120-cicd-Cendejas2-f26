# Continuous Deployment (CD) Documentation/

## Continuous Deployment Project Overview

### Goal
The goal of this project is to automate the deployment of web application from DockerHub to an EC2 server. When a new semantic version is pushed to GitHub, the CI/CD pipeline auto builds the updated Docker image, and replaces the running container.

### Tools
* **GitHub/GitHub Action:** Hosts our source code and runs the CI workflow on new git tags to build and push the container image to DockerHub.
* **GitHub Webhooks:** Sends a signed HTTP `POST` payload to the EC2 instance once the GitHub Actions build succeeds.
* **DockerHub:** Stores the built container images
* **AWS EC2:** Hosts the Ubuntu 26.04 LTS server
* **Docker:** Runs the Apache `httpd` web app container on port 8080:80
* **`adnanh`'s `webhook` & `systemd`:** Runs as the persistent background service that validates incoming GitHub signatures.

### Continuous Deployment Architecture Diagram

```mermaid
flowchart TD
    Dev(["Developer pushes code & git tag (e.g. v1.1.1)"])

    subgraph GitHub ["GitHub (WSU-kduncan/ceg3120-cicd-Cendejas2-f26)"]
        GHA["GitHub Actions: Build & Push Docker Image"]
        GHW["GitHub Webhook: workflow_run (completed + success)"]
    end

    subgraph DockerHub ["DockerHub"]
        DH[("loosegoose38/project6:latest")]
    end

    subgraph AWS ["AWS EC2 Instance (13.222.74.103)"]
        SG["Security Group: Port 9000 (GitHub Hooks IPs) & Port 8080 (Public)"]
        WH["systemd: webhook.service (adnanh/webhook)"]
        Rules{"hooks.json: Valid X-Hub-Signature-256 & success?"}
        Reject["Reject: Hook rules not satisfied"]
        Script["deployment/refresh.sh: stop, rm, pull, run -d --restart always"]
        App["Docker Container: webapp (Port 8080 -> 80)"]
    end

    User(["End User Browser: [http://13.222.74.103:8080](http://13.222.74.103:8080)"])

    Dev --> GHA
    GHA -->|"Push new image"| DH
    GHA -->|"Workflow completes"| GHW
    GHW -->|"POST /hooks/redeploy-webapp"| SG
    SG --> WH
    WH --> Rules
    Rules -->|"No"| Reject
    Rules -->|"Yes"| Script
    Script -->|"docker pull :latest"| DH
    Script -->|"Start new container"| App
    User -->|"HTTP :8080"| SG
    SG --> App
```



## Part 1 - Script a Refresh
* **Instance Name:** `Project 7 - CD`
* **Region:** `us-east-1`
* **AMI:** Ubuntu Server 26.04 LTS (HVM)
* **AMI ID:** `ami-02fffd5f990bcc920`
* **Instance Type:** `t2.medium`
* **Volume Size:** 30 GB

### Security Group Config
| Type           | Protocol | Port   | Soruce                                                                                                                              | Justification                                                      |
|:---------------|:---------|:-------|:------------------------------------------------------------------------------------------------------------------------------------|:-------------------------------------------------------------------|
| **SSH**        | TCP      | `22`   | `163.182.48.194/32` (Home IP)                                                                                                       | restricts SSH access to personal home network                      |
| **SSH**        | TCP      | `22`   | `130.108.0.0/16` (WSU)                                                                                                              | allows SSH access from Wright State University                     |
| **Custom TCP** | TCP      | `8080` | `0.0.0.0/0` (Anywhere-IPv4)                                                                                                         | port the site runs on                                              |
| **Custom TCP** | TCP      | `9000` | `9.234.106.48/28`, `9.234.98.160/28`, `9.234.98.176/28`, `192.30.252.0/22`, `185.199.108.0/22`, `140.82.112.0/20`, `143.55.64.0/20` | restricts webhook listeners to GitHub's official webhook IP ranges |
| **Custom TCP** | TCP      | `9000` | `163.182.48.194/32` (Home IP)                                                                                                       | allows testing of webhook from my home network                     |

### 2. Docker Setup on EC2
`sudo apt update`

`sudo apt install docker.io`

`sudo systemctl start docker`

`sudo systemctl enable docker`

`sudo usermod -aG docker $USER`

`newgrp docker`


To confirm that the installation worked: `docker --version` and `docker run hello-world`

pull and run container image: `docker pull loosegoose38/project6:latest` then `docker run -d --name webapp -p 8080:80 loosegoose38/project6:latest`

`-it` vs `-d` Flags
- `-it`: Attaches the terminal directly to the container's standard input and output.
- `-d`: Runs the container in the background and returns control of the terminal.

#### Verify its working
1. Run `docker ps`
2. `curl -I http://localhost:8080`
3. Open `http://<ELASTIC_IP>:8080`

### Scripting Container Application Refresh
The refresh.sh bash script automates updating the running container on the EC2 instance.

#### Test script
1. Make the Script executable: ` chmod u+x refresh.sh`
2. run it `./refresh.sh`
3. run `docker ps` to verify that the container is up and running
4. Reload `http://<ELASTIC_IP>:8080`

[Bash Script](./deployment/refresh.sh)

## Part 2 - Listen

### Configuring a Webhook Listener on EC2 Instance

#### Installing Webhook
`sudo apt install -y webhook`

#### Confirm it's working
`webhook --versiom`

`which webhook`

#### Summary of Webhook Definition File
The `hooks.json` defines a single hook we called `redeploy-webapp` that listens on part 9000 and executes our refresh script. To ensure it runs smoothly and at the right time, we implement three `and` trigger rules.
- Signature Validation: Shared secret to verify that incoming request originates from GitHub.
- Action Check: Ensures the GitHub actions workflow run has finished.
- Conclusion Check: Ensures workflow succeeded and updated Docker with the image.

#### Verifying the Definition File Loads
`webhook -hooks /home/ubuntu/hooks.json -verbose`

####  verify webhook is receiving payloads that trigger it
- `sudo journalctl -u webhook -f` - lets you see incoming requests, signature validation results, and script execution
- `docker ps` - before and after a webhook delivery to see new container id and time stamp.

[Webhook file](./deployment/hooks.json)

### Configuring a Webhook Service on EC2 Instance

#### Summary of the Webhook Service File
The `webhook.service` file runs webhook automatically in the background.
- [Unit]: Describes the service and waits for both network.target and docker.service to be ready before starting.
- [Service]: Runs as `User=ubuntu` and executes `/usr/bin/webhook -hooks /home/ubuntu/hooks.json -verbose`.
- [Install]: Enable the service under `multi-user.target` so it start automatically when the EC2 instance starts up.

#### Enabling and Starting service
`sudo systemctl daemon-reload`

`sudo systemctl enable webhook`

`sudo systemctl start webhook`

`sudo systemctl status webhook`

#### verify webhook service is capturing payloads and triggering bash script

- confirm `systemctl status webhook` shows active and enabled
- stream the service logs `sudo journalctl -u webhook -f`
- verify log shows the hook executing `refresh.sh` and `docker ps` shows the webapp container with a new container ID.

[Service File](./deployment/webhook.service)

## Part 3

### Configuring a GitHub Webhook
1. Open repo and navigate to **Settings -> Webhooks -> Add webhook**
2. Set **Payload URL** to `http://13.222.74.103:9000/hooks/redeploy-webapp`
3. Set **Content Type** to `application/json`
4. Enter the same shared **Secret** defined in `deployment/hooks.json`
5. under **Which events would you like to trigger this webhook?**, choose **Let me select individual events**, and check only **Workflow runs**
6. click **webhook**

> I chose the workflow run event because I need GitHub to only send the payload after the workflow is finished building and pushing the updated image to my DockerHub.

#### Verifying Successful Payload Delivery
To verify a successful delivery, navigate back to webhooks and this time click on the one you created and move over to its **Recent Deliveries** page and the latest delivery shows a green checkmark.


#### Verifying only triggers when requests are coming from GitHub
To verify, you can send a `POST` request without a valid `X-Hub-Signature-256`.

### GitHub Webhooks vs. DockerHub Webhooks

| Comparison   | GitHub Webhooks                                                                                                         | DockerHub Webhooks                                                                                 |
|:-------------|:------------------------------------------------------------------------------------------------------------------------|:---------------------------------------------------------------------------------------------------|
| Triggers     | Triggered by the workflow_run event, which fires right after GitHub Actions finishes pushing the new image to DockerHub | Triggered by an image push to the DockerHub repo, firing right after the new image tag is uploaded |
| Verification | Sings every payload with `X-Hub-Signature-256` header with a shared secret.                                             | Verification relies on a secret token.                                                             |

#### Deployment Choice
For this I would use GitHub Webhooks for this deployment, Dockerhub lacks cryptographic payload signing. It also ensures that it runs only once the image is ready.
## Testing and Proof

![Instance and Security Group](./screenshots/Instance%20and%20Security%20Group.png)
> EC2 instance running and security group inbound rules

![Docker on the instance](./screenshots/Docker%20on%20the%20instance.png)
> Terminal showing docker --version and docker ps running, no sudo

![Site from your image](./screenshots/Site%20from%20your%20image.png)
> Browser showing my site at its IP.

![Refresh script](./screenshots/Refresh%20script.png)
> Before and after show different container IDs

![Hook loaded](./screenshots/Hook%20loaded.png)
> Hooks properly loaded

![Service, restart policy](./screenshots/Restart%20behavior%20Service%20.png)
> Shows the restart policy is set to always, and the webhook service up and running

![Negative test](./screenshots/Negative%20test%20.png)
> captures response of curl command and that the container ID did not change

![Payload delivery](./screenshots/Payload%20delivery.png)
> captures that are payload was successfully delivered

![End to end](./screenshots/End%20to%20end.png)
![End to end](./screenshots/end2.png)
> Shows my new content being served on the browser as well as docker ps showing new container ID.


## Resources

* [adnanh's webhook Documentation](https://github.com/adnanh/webhook) — Used to configure `hooks.json` structure, command execution, and HMAC-SHA256 `trigger-rule` syntax.
* [GitHub Webhooks Documentation](https://docs.github.com/en/webhooks) — Used to configure the repository webhook, select the `workflow_run` event, and inspect **Recent Deliveries**.
* [GitHub Meta API (`api.github.com/meta`)](https://api.github.com/meta) — Used to retrieve GitHub's official `"hooks"` IPv4 CIDR ranges for AWS Security Group inbound rules on port `9000`.
* [DockerHub Webhooks Documentation](https://docs.docker.com/docker-hub/webhooks/) — Used to research and compare DockerHub webhooks against GitHub webhooks.
* [Linux Handbook - How to Create a systemd Service](https://linuxhandbook.com/create-systemd-services/) — Used as a reference for writing, enabling, and managing `webhook.service`.
* **Gemini:** Used to help breakdown the more complex topics, create the mermaid diagram, and general questions or troubleshooting.