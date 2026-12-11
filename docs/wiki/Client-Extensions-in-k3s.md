The `k3s` service runs a single-node Kubernetes cluster next to Liferay and deploys the workspace's client extensions into it the way Liferay Cloud Native does: the platform's `liferay-client-extension` Helm chart renders each one, and the DXP operator registers it with Liferay. Use it to build, run and debug microservice client extensions, including ones that call Liferay over OAuth 2.

For how it works inside (deploy ordering, network paths, the `PortalK8sAgent`), see the [recipe README](https://github.com/liferay/liferay-environment-composer/blob/master/compose-recipes/k3s/README.md).

## Enable k3s

[Enable the service](Configuring-the-Environment#enable-a-service) `k3s`:

```properties
lr.docker.environment.service.enabled[k3s]=true
```

`./gradlew start` then brings up the cluster, installs the DXP operator and deploys every client extension under `client-extensions/`. The host needs only Docker: Helm and the other tools run in containers.

Also [enable a database](Database-Service#enable-a-database), e.g. `lr.docker.environment.service.enabled[postgres]=true`. The image's built-in Hypersonic database can lock up once client extensions call Liferay at the same time, for example object actions.

## Open Liferay

Open Liferay at `http://<project>.localtest.me`, the namespaced link that `lec ports` prints for the `k3s` container. `localtest.me` resolves to `127.0.0.1`, so no hosts file entry is needed.

The k3s service makes `<project>.localtest.me` the default instance's virtual host. Client extensions call Liferay at that host, and they only accept browser requests from it (CORS), so `http://localhost:8080` works for Liferay itself but not for client extensions.

Liferay applies the host on every startup, also to an existing or imported database. If the default instance's host is still `localhost`, `deployClientExtensions` warns that client extensions cannot reach Liferay. Importing a database adds `.localtest.me` to its other virtual hosts (see [Import a database](#import-a-database)).

## Add client extensions

Put client extensions anywhere under `client-extensions/`:

| Form | Example |
|:--|:--|
| A Workspace project | Built from source in this workspace |
| A `*.zip` | The `dist/*.zip` of another workspace |
| A directory with `LCP.json` | An unpacked client extension |

Each serving client extension is reachable at `http://<sid>.<vid>.localtest.me`, where `<sid>` is its `LCP.json` `id` and `<vid>` its virtual instance (`default` for the default instance).

## Set replicas, env and schedules

Settings that a Liferay Cloud Native environment keeps in its `liferay.yaml` (replicas, env, probes, resources, a CronJob schedule) can be given in the same format, so the file from the GitOps repository works as is. An entry with a `descriptor` and a `version` that no client extension in the workspace matches is pulled from its registry with your Docker login. See [Environment settings in `liferay.yaml`](https://github.com/liferay/liferay-environment-composer/blob/master/compose-recipes/k3s/README.md#environment-settings-in-liferayyaml).

## Virtual instances

A client extension registers in the default instance unless you map it to another one in `client-extensions/virtual-instances.properties`:

```properties
liferay-sample-custom-element-1 = acme
```

The instance must exist in Liferay. See [Virtual instances](https://github.com/liferay/liferay-environment-composer/blob/master/compose-recipes/k3s/README.md#virtual-instances) for how its objects are named.

## Import a database

[Importing a database dump](Database-Service#import-a-database-dump) adds `.localtest.me` to its virtual hosts in a workspace with k3s, instead of `.localhost`. Open each instance at `http://<virtual host>.localtest.me`, and its client extensions reach it at the same host. The default instance's host becomes `<project>.localtest.me`.

## Redeploy and inspect

| Task | What it does |
|:--|:--|
| `./gradlew deployClientExtensions` | Build or unpack every client extension and deploy it, and remove ones that are gone |
| `./gradlew :client-extensions:<project>:deployToK3s` | Rebuild one client extension and deploy it again |
| `./gradlew renderClientExtensions` | Print the chart values without deploying |
| `./gradlew clientExtensionStatus` | Show the client extensions and their status |
| `./gradlew k3sKubeconfig` | Write a kubeconfig for `kubectl` to `build/kubeconfig`, with its context named after the project |

Client extension pod logs stream into the `./gradlew start` output. If a client extension does not become ready, `deployClientExtensions` prints its status and the end of its pod logs, deploys the others, and fails at the end with the list of the ones that did not deploy.

## Use another chart or operator

The chart and the DXP operator come from Liferay's public Helm registry. To use other versions or a local chart directory:

```properties
lr.docker.environment.k3s.cx.chart=<OCI reference or local chart directory>
lr.docker.environment.k3s.cx.chart.version=<version>
lr.docker.environment.k3s.dxp.operator.chart=<OCI reference or local chart directory>
lr.docker.environment.k3s.dxp.operator.chart.version=<version>
lr.docker.environment.k3s.dxp.operator.image=<image repository>
```