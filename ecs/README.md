# Run Gatling on Amazon ECS Fargate

Run the container as a standalone task. It runs one simulation and exits.
The [task definition template](task-definition.json) defaults to the GHCR
image published from `master` and uses Linux on x86-64. For reproducible runs,
set the image to a published digest. Use an ARM64 task definition only with
an image that includes a Linux ARM64 manifest.

## Prerequisites

- AWS CLI, `jq`, and an existing ECS cluster.
- A subnet and a security group that allow outbound HTTPS to the image
  registry and the simulation target. The example uses a public subnet with an
  internet gateway and enables a public IP. For a private subnet with NAT,
  leave `ECS_ASSIGN_PUBLIC_IP` unset. The task needs no inbound rules.
- A CloudWatch Logs log group in the task's Region and an ECS task execution
  role with permission to create log streams and write log events there.
  The identity registering and launching the task must be allowed to pass
  the ECS roles it uses.

## Register and run

Run these commands from the repository root. Replace the example values with
your AWS settings. Create the log group once if it does not already exist.

```bash
export AWS_REGION=ap-northeast-1
export ECS_CLUSTER=your-ecs-cluster
export ECS_SUBNET=subnet-0123456789abcdef0
export ECS_SECURITY_GROUP=sg-0123456789abcdef0
export ECS_EXECUTION_ROLE_ARN=arn:aws:iam::123456789012:role/ecsTaskExecutionRole
export ECS_ASSIGN_PUBLIC_IP=ENABLED

aws --region "$AWS_REGION" logs create-log-group --log-group-name /ecs/gatling-bench-demo
mise run ecs:run
```

You can also run `./ecs/run-task.sh` directly. Each invocation registers a
task definition revision, starts a standalone task, and waits for it to stop.
The wrapper prints the task ARN and stop details and returns the Gatling
container's exit code. If the container never starts, the wrapper returns
`1`. Interrupting the wrapper stops local monitoring. The ECS task continues
running.

To read the CloudWatch logs, replace `TASK_ID` with the final component of
the task ARN printed by the wrapper.

```bash
aws --region "$AWS_REGION" logs tail /ecs/gatling-bench-demo --log-stream-names ecs/gatling/TASK_ID
```

## Optional task settings

Set `ECS_IMAGE` or `ECS_LOG_GROUP` to override the template defaults.
For other changes, copy the template, edit the fields below, and set
`ECS_TASK_DEFINITION` to the path of your copy. Keep the Gatling container
named `gatling` so the wrapper can report its exit code.

| Use case | Task definition settings |
| --- | --- |
| Treasure Data simulation | Set the container's `environment` entry `SIMULATION_CLASS` to `io.github.yuokada.simulations.TdBasicSimulation`. Set a container `secrets` entry with `name` set to `TD_API_KEY` and `valueFrom` set to the Secrets Manager ARN. Grant the execution role access to that secret. |
| Persist HTML reports | Set the container's `environment` entry `S3_BUCKET` to the bucket name. Set `taskRoleArn` at the top level and grant that role `s3:PutObject` on the bucket's `gatling-results/*` objects. |
| Pull a private GHCR image | Set the container's `repositoryCredentials.credentialsParameter` to the Secrets Manager ARN for the registry credentials. Grant the execution role access to that secret. |

The default simulation requests `https://example.com` and requires no Treasure
Data secret. Without `S3_BUCKET`, HTML reports are stored on the task's
ephemeral filesystem and are lost when the task stops.
