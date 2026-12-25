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
  set `assignPublicIp=DISABLED`. The task needs no inbound rules.
- A CloudWatch Logs log group in the task's Region and an ECS task execution
  role with permission to create log streams and write log events there.
  The identity registering and launching the task must be allowed to pass
  the ECS roles it uses.

## Register and run

Run these commands from the repository root. Replace the example values with
your AWS settings. Create the log group once if it does not already exist.

```bash
export AWS_DEFAULT_REGION=ap-northeast-1
cluster=your-ecs-cluster
subnet=subnet-0123456789abcdef0
security_group=sg-0123456789abcdef0
execution_role_arn=arn:aws:iam::123456789012:role/ecsTaskExecutionRole
log_group=/ecs/gatling-bench-demo
image=ghcr.io/yuokada/gatling-bench-demo:master

aws logs create-log-group --log-group-name "$log_group"

task_definition=$(jq \
  --arg role "$execution_role_arn" \
  --arg region "$AWS_DEFAULT_REGION" \
  --arg log_group "$log_group" \
  --arg image "$image" \
  '.executionRoleArn = $role
   | .containerDefinitions[0].image = $image
   | .containerDefinitions[0].logConfiguration.options["awslogs-region"] = $region
   | .containerDefinitions[0].logConfiguration.options["awslogs-group"] = $log_group' \
  ecs/task-definition.json)

task_definition_arn=$(aws ecs register-task-definition \
  --cli-input-json "$task_definition" \
  --query 'taskDefinition.taskDefinitionArn' --output text)

run_result=$(aws ecs run-task \
  --cluster "$cluster" --launch-type FARGATE \
  --task-definition "$task_definition_arn" \
  --network-configuration "awsvpcConfiguration={subnets=[$subnet],securityGroups=[$security_group],assignPublicIp=ENABLED}")
task_arn=$(jq -er 'if (.failures | length) > 0 then error(.failures | tostring) else .tasks[0].taskArn end' <<< "$run_result")
```

After the task starts, wait for it to stop and check the container exit code.
A successful run has an exit code of `0`. If the container never started,
check `stoppedReason` and the container's `reason`.

```bash
aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task_arn"
aws ecs describe-tasks --cluster "$cluster" --tasks "$task_arn" \
  --query 'tasks[0].{stoppedReason:stoppedReason,containers:containers[].{name:name,exitCode:exitCode,reason:reason}}'
aws logs tail "$log_group" --log-stream-names "ecs/gatling/${task_arn##*/}"
```

## Optional task settings

Apply these fields to the rendered task definition before registering it.

| Use case | Task definition settings |
| --- | --- |
| Treasure Data simulation | Set the container's `environment` entry `SIMULATION_CLASS` to `io.github.yuokada.simulations.TdBasicSimulation`. Set a container `secrets` entry with `name` set to `TD_API_KEY` and `valueFrom` set to the Secrets Manager ARN. Grant the execution role access to that secret. |
| Persist HTML reports | Set the container's `environment` entry `S3_BUCKET` to the bucket name. Set `taskRoleArn` at the top level and grant that role `s3:PutObject` on the bucket's `gatling-results/*` objects. |
| Pull a private GHCR image | Set the container's `repositoryCredentials.credentialsParameter` to the Secrets Manager ARN for the registry credentials. Grant the execution role access to that secret. |

The default simulation requests `https://example.com` and requires no Treasure
Data secret. Without `S3_BUCKET`, HTML reports are stored on the task's
ephemeral filesystem and are lost when the task stops.
