# cert-infra

The shared foundation for the cert-* projects, and the hub cluster.

| Path | What | Applied by |
|---|---|---|
| `bootstrap/` | AWS foundation: VPC, DNS zones, IAM roles, buckets, budget | hand only (see `bootstrap/README.md`) |
| `*.tf` (root) | The `cert-infra` EKS cluster (the hub) and Argo CD | GitHub Actions: plan on PR, apply on `main` after approval |
| `argocd/` | What Argo CD syncs on the hub (`root/`) and its Helm values | Argo CD |

## Access

```sh
aws eks update-kubeconfig --name cert-infra --region us-east-1
kubectl -n argocd port-forward svc/argocd-server 8080:80
# http://localhost:8080, user admin, password:
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

## Manual installs (every cluster)

Run these once per cluster, after its stack is applied. The Pod Identity
associations already exist, so neither needs credentials configured.
Swap `CLUSTER` for the cluster name.

```sh
CLUSTER=cert-infra
VPC_ID=$(aws eks describe-cluster --name "$CLUSTER" --query cluster.resourcesVpcConfig.vpcId --output text)

# AWS Load Balancer Controller
helm upgrade --install aws-load-balancer-controller aws-load-balancer-controller \
  --repo https://aws.github.io/eks-charts --version 3.8.0 \
  --namespace kube-system \
  --set clusterName="$CLUSTER" \
  --set region=us-east-1 \
  --set vpcId="$VPC_ID" \
  --set serviceAccount.name=aws-load-balancer-controller

# EBS CSI driver + gp3 as the default StorageClass
helm upgrade --install aws-ebs-csi-driver aws-ebs-csi-driver \
  --repo https://kubernetes-sigs.github.io/aws-ebs-csi-driver --version 2.70.0 \
  --namespace kube-system \
  --set 'storageClasses[0].name=gp3' \
  --set 'storageClasses[0].annotations.storageclass\.kubernetes\.io/is-default-class=true' \
  --set 'storageClasses[0].parameters.type=gp3' \
  --set 'storageClasses[0].volumeBindingMode=WaitForFirstConsumer' \
  --set 'storageClasses[0].allowVolumeExpansion=true'
```
