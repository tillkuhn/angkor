# TODO

## WiP: Migrate EC2 instance from Amazon Linux 2 (EOL) to Amazon Linux 2023

Branch: `al2023-migration`

**Approach:** run a temporary *candidate* instance on AL2023 next to the AL2 prod instance. It has no EIP and no DNS
record, so it's reachable via SSH only. Test it, then switch prod over. Downtime is acceptable, but rolling back
after a full switch would be messy, hence the side-by-side test.

### Done

- [x] `templates/user-data-al2023.sh`: AL2023 version of the user-data template (dnf, cronie, certbot venv,
      native postgresql, IMDSv2). The last line runs `appctl.sh ${appctl_targets}`: `all` for prod, a
      side-effect-free subset for the candidate.
- [x] `files/appctl.sh`: region lookup uses an IMDSv2 token (also works on AL2)
- [x] `modules/ec2/main.tf`: `data.aws_ami.candidate` + `aws_instance.candidate` (count-toggled, IMDSv2 with
      hop limit 2, `root_block_device`)

### Open: wire up the candidate (code does NOT validate yet)

- [ ] `modules/ec2/variables.tf`: add `candidate_enabled` (bool, default false), `candidate_user_data` (string,
      default ""), `candidate_ami_names` (default `["al2023-ami-2023.*-arm64"]`, which excludes `-minimal`)
- [ ] `modules/ec2/outputs.tf`: candidate public IP, instance id, AMI name
- [ ] root `main.tf` / `variables.tf`: pass `candidate_enabled` and
      `candidate_user_data = templatefile("templates/user-data-al2023.sh", {..., appctl_targets = "deploy-ui deploy-docs"})`
- [ ] root `outputs.tf`: `ssh ec2-user@<candidate-ip>` hint
- [ ] Until the cutover, consider `ignore_changes = [ami]` on the prod instance, so a new AL2 AMI doesn't
      replace prod on the next apply

### Open: test on the candidate (via SSH)

Do **not** run `all`, `init-cron` or `deploy-tools` there while prod is running: cron backups would overwrite
prod's S3 backups, and polly would compete for the `ci.appctl.sh` Kafka consumer group. Be careful with
`deploy-api` too, since it connects to the prod DB.

- [ ] `cat /var/log/cloud-init-output.log`: no errors
- [ ] `docker --version`, `docker-compose --version`, `docker-compose pull`
- [ ] `./appctl.sh setup pull-secrets`: AWS_REGION resolved (IMDSv2), secrets pulled from Phase
- [ ] `./appctl.sh deploy-ui deploy-docs`: containers up, `docker ps`
- [ ] `certbot --version`, `sudo certbot certificates` (certs restored from S3)
- [ ] `systemctl status crond`, `run-parts --test /etc/cron.daily`
- [ ] `psql --version`, python3 + flask/boto3/pynacl (webhook)
- [ ] Optional: `./appctl.sh deploy-api`, then stop it again

### Open: cutover

- [ ] Rollback insurance: `aws ec2 create-image --no-reboot --instance-id <prod>`. AL2 AMIs may no longer be
      found via the `amzn2-ami-hvm*` filter after EOL, so `git revert` alone isn't a reliable rollback.
- [ ] Prod: `aws_instance_ami_names = ["al2023-ami-2023.*-arm64"]`, user-data → `user-data-al2023.sh` with
      `appctl_targets = "all"`, add `metadata_options` and `root_block_device` (replacing `ebs_block_device`)
- [ ] Set `candidate_enabled = false` in the same apply
- [ ] Check after apply: EIP associated, site reachable, cron jobs and polly running
- [ ] Clean up: remove `templates/user-data.sh` (AL2), rename the `amazon-linux-2` data source, update the
      `user` output comment, update `ami_info`

### Unrelated findings

- [ ] `outputs.tf` has a commented-out line with what looks like a real Confluent API key/secret in plain text.
      Rotate the key and remove the comment (it's in the git history).
