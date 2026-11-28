# yandex-talos-image

This runbook shows you how to import a [Talos Linux](https://www.siderolabs.com/talos-linux) disk image from [Image Factory](https://github.com/siderolabs/image-factory) into [Yandex Compute Cloud](https://yandex.cloud/en/services/compute).

## Manual import

> These examples assume you’ve configured the Yandex Cloud CLI and have the following roles in the target folder.
>
> - `compute.editor` or `compute.admin` - [Compute Cloud roles](https://yandex.cloud/en/docs/compute/security/)
> - `storage.editor` or `storage.admin` - [Object Storage roles](https://yandex.cloud/en/docs/storage/security/)

The examples use Talos `v1.14.7` on `amd64`. Replace the bucket name `talos-image-example` with your own. The command output shown below is illustrative.

### 1. Choose a private staging bucket

Use an existing private Standard Object Storage bucket or [create one](https://yandex.cloud/en/docs/storage/tools/yc-cli#create-a-bucket).

```bash
yc storage bucket create talos-image-example \
  --default-storage-class STANDARD
```

### 2. Get the schematic ID

Submit [schematic.yaml](schematic.yaml) to [Image Factory](https://github.com/siderolabs/image-factory/blob/main/docs/api.md). Use the returned ID in the download URL and Object Storage key. If you customize the schematic, replace the example ID throughout.

```bash
curl https://factory.talos.dev/schematics \
  --header 'Content-Type: application/yaml' \
  --data-binary @schematic.yaml \
  --fail \
  --silent \
  --show-error |
jq --raw-output --exit-status .id
```

Example output

```text
376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba
```

### 3. Stage the QCOW2

Download the QCOW2 image and upload it to Object Storage.

```bash
curl https://factory.talos.dev/image/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba/v1.14.7/metal-amd64.qcow2 \
  --output talos-v1.14.7-metal-amd64.qcow2 \
  --fail \
  --silent \
  --show-error \
  --location

yc storage s3 cp talos-v1.14.7-metal-amd64.qcow2 \
  s3://talos-image-example/talos/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba/v1.14.7/metal-amd64.qcow2
```

### 4. Create a presigned URL

Create a temporary [presigned URL](https://yandex.cloud/en/docs/storage/operations/objects/link-for-download) that gives Compute Cloud access to the [uploaded object](https://yandex.cloud/en/docs/compute/operations/image-create/upload).

```bash
yc storage s3 presign \
  s3://talos-image-example/talos/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba/v1.14.7/metal-amd64.qcow2 \
  --expires-in 3600
```

Example output

```text
https://storage.yandexcloud.net/talos-image-example/talos/376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba/v1.14.7/metal-amd64.qcow2?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=YCAJEETNCZxsWxOLFpJ9TNrQE%2F20261128%2Fru-central1%2Fs3%2Faws4_request&X-Amz-Date=20261128T173257Z&X-Amz-Expires=3600&X-Amz-Signature=8b8af7dde961d50c305643c58f99d0ef1ccddf3b4ef6a8508d7b26ea3c485b62&X-Amz-SignedHeaders=host
```

### 5. Create a Compute Cloud image

Use the presigned URL to [create an image](https://yandex.cloud/en/docs/compute/operations/image-create/upload) in Compute Cloud.

```bash
yc compute image create \
  --name talos-v1-14-7-amd64-factory-376567988ad3 \
  --description 'Talos v1.14.7 metal-amd64 from Image Factory. Schematic 376567988ad370138ad8b2698212367b8edcb69b5fd68c80be1f2ec7d603b4ba' \
  --hardware-generation-id generation2 \
  --os-type linux \
  --source-uri '<presigned URL from step 4>' \
  --format json |
jq --raw-output --exit-status .id
```

Example output

```text
fd8a1b2c3d4e5f6g7h8j
```

### 6. Verify the image

Replace the example ID with the one returned by Compute Cloud. Once the image shows `READY` and `generation2: true`, use its ID to [create a VM](https://yandex.cloud/en/docs/compute/operations/vm-create/create-from-user-image).

```bash
yc compute image get --id fd8a1b2c3d4e5f6g7h8j --format json |
  jq '{id, status, generation2: (.hardware_generation.generation2_features | type == "object")}'
```

Example output

```json
{
  "id": "fd8a1b2c3d4e5f6g7h8j",
  "status": "READY",
  "generation2": true
}
```

## Run the import with GitHub Actions

The [Import Talos image workflow](.github/workflows/import-talos-image.yml) automates these steps. It reuses the staged QCOW2 file if it exists and skips the import if an image with the same name already exists. The run summary gives you the schematic ID and the Compute Cloud image ID.

1. Grant a Yandex Cloud service account `compute.editor` on the target folder and `storage.uploader` on the staging bucket.
2. [Configure](https://yandex.cloud/en/docs/iam/tutorials/wlif-github-integration) Yandex workload identity federation for GitHub.
3. Add these repository variables under **Settings → Secrets and variables → Actions → Variables**.

    | Variable                | Value                                |
    | ----------------------- | ------------------------------------ |
    | `YC_SERVICE_ACCOUNT_ID` | Federated Yandex service account ID  |
    | `YC_FOLDER_ID`          | Target Compute Cloud folder ID       |
    | `YC_IMAGE_BUCKET`       | Existing private staging bucket name |

4. Open **Actions → Import Talos image → Run workflow** and select the default branch. The release defaults to `v1.14.7`.

To change the CLI version or the Talos image architecture, edit `YC_VERSION` or `ARCH` in the workflow.

## What's next?

> These examples assume you’ve configured the Yandex Cloud CLI and have the following roles in the target folder.
>
> - `compute.editor` or `compute.admin` - [Compute Cloud roles](https://yandex.cloud/en/docs/compute/security/)
> - `vpc.publicAdmin` or `vpc.admin` - [VPC roles](https://yandex.cloud/en/docs/vpc/security/)

Use the imported image to create a Talos VM with Terraform.

In the `locals` block in [example/main.tf](./example/main.tf), set `folder_id` and `subnet_id` for your environment. Set `image_id` to the ID returned by the import. Then apply the configuration.

```bash
cd example
export YC_TOKEN="$(yc iam create-token)"
terraform init
terraform apply
terraform output -json node
```

Example output

```json
{
  "name": "talos-demo-1",
  "private_ip": "10.128.0.10",
  "public_ip": "84.201.128.177"
}
```

Use the `public_ip` from the Terraform output to check that the Talos API responds in maintenance mode.

```bash
talosctl version --insecure --nodes 84.201.128.177
```

Example output

```text
Client:
        Tag:         v1.14.4
        SHA:         undefined
        Built:       2026-10-16T09:27:53Z
        Go version:  go1.27.2
        OS/Arch:     darwin/arm64
Server:
        NODE:        84.201.128.177
        Tag:         v1.14.7
        SHA:         55021d7c
        Built:
        Go version:  go1.26.11
        OS/Arch:     linux/amd64
        Enabled:
```

If the output includes a `Server` section, the Talos API is responding and you can continue with [cluster setup](https://docs.siderolabs.com/talos/v1.14/getting-started/prodnotes).
