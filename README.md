# Fluent Logging Architecture - Fluent Bit, Fluentd, Elasticsearch & Kibana (EFK)

I will explain how we can create a solid logging architecture using Fluent Bit, Fluentd, Elasticsearch, and Kibana.

## Overview

We will deploy an EKS cluster using Terraform. Then, you will configure `kubectl` using the Terraform output and verify that your cluster is ready to use. This example contains the configuration to provision a VPC, security groups, and an EKS cluster with the following architecture:

![EKS_Architecture_Diagram](./assests/img/eks_architecture.png)

The configuration defines a new VPC in which to provision the cluster, and uses the public EKS module to create the required resources, including Auto Scaling Groups, security groups, and IAM Roles and Policies.

Monitoring and logging are enabled by using the EFK stack, which consists of Fluent Bit acting as a DaemonSet in the Kubernetes cluster. Fluent Bit collects and forwards stdout logs to Fluentd, which subsequently sends the logs to the Elasticsearch cluster. Finally, the logs are visualized using Kibana.

![EFK_Architecture_Diagram](assests/img/fluentd_fluent-bit_architecture_pattern.png)

## Deployment Instructions 
### Prerequisites
* AWS CLI configured with admin access
* Terraform >= 1.6
* kubectl & aws-iam-authenticator installed
* Helm

1. Clone the repository
```Bash
git clone https://github.com/jgamboa7/EFK-Stack.git
cd CloudSolutions
```
2. Initialize Terraform
```Bash
terraform init
```
3. Validate configuration
```Bash
terraform validate
```
4. Deploy Infrastructure
```Bash
terraform apply -auto-approve -var-file=<tfvars_name>
```
5. Configure kubectl to connect to EKS cluster
```Bash
aws eks --region $(terraform output -raw region) update-kubeconfig \
  --name $(terraform output -raw cluster_name)
```
6. Verify connection
```Bash
kubectl cluster-info

Kubernetes control plane is running at https://39C56A779C40A0897CE68637AF41FC2A.gr7.eu-central-1.eks.amazonaws.com
CoreDNS is running at https://39C56A779C40A0897CE68637AF41FC2A.gr7.eu-central-1.eks.amazonaws.com/api/v1/namespaces/kube-system/services/kube-dns:dns/proxy

To further debug and diagnose cluster problems, use 'kubectl cluster-info dump'.
```
```Bash
kubectl get nodes

NAME                                          STATUS   ROLES    AGE   VERSION
ip-10-0-1-172.eu-central-1.compute.internal   Ready    <none>   81m   v1.33.5-eks-113cf36
ip-10-0-1-7.eu-central-1.compute.internal     Ready    <none>   81m   v1.33.5-eks-113cf36
ip-10-0-2-153.eu-central-1.compute.internal   Ready    <none>   81m   v1.33.5-eks-113cf36
ip-10-0-3-118.eu-central-1.compute.internal   Ready    <none>   81m   v1.33.5-eks-113cf36
```
8. You have now provisioned an EKS cluster, configured kubectl, and verified that your cluster is ready to use.

### Install AWS-elb-controller
#### Prerequisites:
* Cluster Name
* service Account ARN for aws-load-balancer-controller role

1. You will find the Helm chart in the folder aws-load-banalancer-controller.

2. Helm does not install automatically the Crds. Therefore, manual installation is required or can be done through automation.
``` Bash
kubectl apply -f aws-load-balancer-controller/crds/crds.yaml 
```

3. Install the AWS Load Balancer Controller (Input values for `serviceAccount_ARN` and `vpcId` )
```Bash
helm upgrade --install aws-load-balancer-controller ./aws-load-balancer-controller \
-f ./aws-load-balancer-controller/elbvalues.yaml \
-n kube-system \
--set clusterName=elastic-cluster \
--set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=<serviceAccount_ARN> \
--set vpcId=<VPC_id> \
--version 1.14.0
```

4. Verify that the controller is installed
```Bash
kubectl get deployment -n kube-system aws-load-balancer-controller
```

An example output is as follows
```Bash
NAME                           READY   UP-TO-DATE   AVAILABLE   AGE
aws-load-balancer-controller   2/2     2            2           84s
```

### Install Elasticsearch

1. Elasticsearch's storageclass
```Bash
kubectl apply -f ./k8s/storageclass/es-storageclass.yaml
```

2. Install elasticsearch Helm chart
```Bash
helm upgrade --install elk-elasticsearch ./elastic_stack/elasticsearch/ \
-n elastic-stack  \
-f ./elastic_stack/elasticsearch/esvalues.yaml --create-namespace
```

3. Verify that all cluster members come up.
```Bash
kubectl get pods --namespace=<namespace> -l "app=elasticsearch-master" -w
```

4. Retrieve elastic user's password.
```Bash
kubectl get secret elasticsearch-master-certs \
-n elastic-stack -o jsonpath='{.data.password}' | base64 --decode
```

### Install Kibana

1. Install Kibana Helm Chart
```Bash
helm upgrade --install elk-kibana ./elastic_stack/kibana -n elastic-stack 
```

2. Verify that the pod comes up.
```Bash
kubectl get pods --namespace=<namespace> -l "app=kibana" -w
```

3. On this example, there is no registered domain. Therefore, we require a workaround using the hosts file. On the ingress block, we define the host as follow:
```Bash
hosts:
    - host: kibana.local
      paths:
        - path: /
```

Retrieve the Load Balancer DNS and get its IP address using `nslookup`.
```Bash
nslookup <LoadBalancer_DNS>
```

Go to `/etc/hosts` on linux and `c://Windows/System32/Drivers/etc/hosts` on windows and add the following line.
```Bash
sudo vim hosts

<LoadBalance_IP> kibana.local
```

Doing so, `kibana.local` is now accessible through the browser.

### Install Fluentd

1. Install Fluentd Helm Chart
```Bash
helm upgrade --install fluentd ./elastic_stack/fluentd \
-n elastic-stack \
-f ./elastic_stack/fluentd/fluentvalues.yaml
```

2. Verify that the pod comes up.
```Bash
kubectl get pods --namespace=<namespace> -l "app.kubernetes.io/name:fluentd" -w
```

3. Apply the network policy 
```Bash
kubectl apply -f ./k8s/network-policies/fluentd-netpol.yaml
```

### Install Fluent-bit

1. Install Fluentd Helm Chart
```Bash
helm upgrade --install fluent-bit ./elastic_stack/fluent-bit \
-n elastic-stack \
-f ./elastic_stack/fluent-bit/bitvalues.yaml
```

2. Verify that the pod comes up.
```Bash
kubectl get pods --namespace=<namespace> -l "app.kubernetes.io/name:fluent-bit" -w
```

At this point, our logs should have started flowing into Elasticsearch. we can have a look at them on Kibana by Clicking on `management` -> `stack management` from the sidebar in Kibana. Choose `Index Patterns` on the screen that opens. (In some installations, you may find this section with `management` -> `index patterns` )

![kibana_index_patterns](assests/img/kibana_snapshot_index_patterns.png)

When we switch to the Discovery section on Kibana, we can view our logs.

![kibana_index_patterns](assests/img/kibana_discovery.png)

Directly forwarding all logs from Fluent Bit to Elasticsearch risks Kubernetes cluster bottlenecking under heavy load or potential crashes from resource-intensive Fluent Bit pods. To mitigate this risk and achieve significant memory savings, we configured Fluent Bit solely for log forwarding. This decision necessitates the deployment and maintenance of a separate Fluentd aggregation layer.

## Authors

Project created and maintained by [Jose Gamboa](https://github.com/jgamboa7)