# cert-infra

The shared foundation for the cert-* projects, and the hub cluster.

| Path | What | Applied by |
|---|---|---|
| `bootstrap/` | AWS foundation: VPC, DNS zones, IAM roles, buckets, budget | hand only (see `bootstrap/README.md`) |
| `*.tf` (root) | The `cert-infra` EKS cluster (the hub) and Argo CD | GitHub Actions: plan on PR, apply on `master` after approval |
| `argocd/` | What Argo CD syncs on the hub (`root/`) and its Helm values | Argo CD |

## Access

```sh
aws eks update-kubeconfig --name cert-infra --region us-east-1
kubectl -n argocd port-forward svc/argocd-server 8080:80
# http://localhost:8080, user admin, password:
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
```

## Shared add-ons

Argo CD installs these on every cluster whose Argo cluster secret has the label
`addons: "true"` (one ApplicationSet each in `argocd/root/`):

| Add-on | Gives you |
|---|---|
| cert-manager | ClusterIssuers `letsencrypt` and `letsencrypt-staging` |
| external-dns | Records in `cert.trentonvanderwert.com` and `cert.internal` for annotated Services and for HTTPRoutes |
| External Secrets Operator | ClusterSecretStore `aws-secrets-manager` (reads `<cluster>/*`; the exceptions are in `bootstrap/iam-pods.tf`) |
| Envoy Gateway | GatewayClass `envoy` (each Gateway creates one public NLB) |

Our own settings for them are in `argocd/addon-config/`.

Two more go to **every** registered cluster, whatever its labels, because they
have to clean up load balancers and volumes when a cluster is switched off:

| Add-on | Gives you |
|---|---|
| AWS Load Balancer Controller | NLBs for Services with `loadBalancerClass: service.k8s.aws/nlb` |
| EBS CSI driver | The default StorageClass `gp3` (encrypted) |

Check a cluster (needs no load balancer):

```sh
kubectl get clusterissuer,clustersecretstore,gatewayclass
kubectl apply -f test/addons.yaml
kubectl -n addons-test wait certificate/tls --for=condition=Ready --timeout=5m
dig +short CNAME addons-test.cert.trentonvanderwert.com @1.1.1.1   # example.com.
kubectl delete -f test/addons.yaml   # external-dns removes the record too
```
