# Integraciones en la ficha del servicio

La ficha de un componente reúne en un solo sitio su estado en el clúster, su sincronización en
Argo CD y sus paneles de métricas (OE4 y OE6). Cada integración lee una anotación del
`catalog-info.yaml` (contrato en [catálogo](catalogo.md)) y solo aparece en las entidades que la
declaran.

| Integración | Dónde se ve                                                                    | Anotación                                                            | Plugin                                   |
| ----------- | ------------------------------------------------------------------------------ | -------------------------------------------------------------------- | ---------------------------------------- |
| Kubernetes  | Pestaña _Kubernetes_: pods, réplicas, errores, uso de CPU y memoria            | `backstage.io/kubernetes-id` (y `backstage.io/kubernetes-namespace`) | `@backstage/plugin-kubernetes` + backend |
| Argo CD     | Tarjeta en _Overview_ (sincronización y salud) y pestaña _Argo CD_ (historial) | `argocd/app-name`                                                    | `@roadiehq/backstage-plugin-argo-cd`     |
| Grafana     | Tarjeta en _Overview_ con los paneles del servicio                             | `grafana/dashboard-selector`                                         | `@backstage-community/plugin-grafana`    |

## Compatibilidad con el sistema de _frontend_

El portal usa el nuevo sistema de _frontend_ (`createApp` de `@backstage/frontend-defaults`,
predeterminado desde Backstage 1.49) con descubrimiento automático de paquetes
(`app.packages: all`). Un plugin solo se integra sin código si publica un punto de entrada
`/alpha` marcado como `@backstage/FrontendPlugin`. Comprobado el 23/11/2026 con Backstage 1.56.0:

| Paquete                                      | Versión | `/alpha` (nuevo _frontend_)           | Extensiones                                                                                              | Decisión                                            |
| -------------------------------------------- | ------- | ------------------------------------- | -------------------------------------------------------------------------------------------------------- | --------------------------------------------------- |
| `@backstage/plugin-kubernetes`               | 0.12.x  | Sí                                    | `entity-content:kubernetes/kubernetes`                                                                   | Usado                                               |
| `@roadiehq/backstage-plugin-argo-cd`         | 2.13.1  | Sí                                    | `entity-card:argocd/overviewCard`, `entity-card:argocd/historyCard`, `entity-content:argocd/ArgoCdPage`  | Usado                                               |
| `@roadiehq/backstage-plugin-argo-cd-backend` | 4.9.0   | No aplica (_backend_)                 | —                                                                                                        | Descartado: con una sola instancia basta el _proxy_ |
| `@backstage-community/plugin-redhat-argocd`  | 2.3.0   | Parcial (sin marca de descubrimiento) | —                                                                                                        | Descartado: sin versiones desde enero de 2026       |
| `@backstage-community/plugin-grafana`        | 1.2.0   | Sí                                    | `entity-card:grafana/dashboards`, `entity-card:grafana/alerts`, `entity-card:grafana/overview-dashboard` | Usado (solo `dashboards`)                           |

No hace falta tocar `packages/app/src/App.tsx`: las extensiones se activan, desactivan y filtran
en `app.extensions` de `app-config.yaml`. Allí se ajusta:

- La tarjeta y la pestaña de Argo CD se filtran por `argocd/app-name`: por defecto el plugin las
  muestra en todos los componentes, aunque no tengan Application.
- La tarjeta de historial de Argo CD se desactiva, porque es el contenido de su pestaña.
- La tarjeta de alertas de Grafana se desactiva: el contrato de observabilidad solo incluye
  paneles.

## Cómo se conecta cada integración

Ninguna credencial llega al navegador. El _frontend_ llama al _backend_ del portal, que añade la
credencial y reenvía la petición. Todas las credenciales son de **solo lectura**.

```text
Navegador ──► backend del portal ──► API de Kubernetes   cuenta de servicio idp-portal (ClusterRole de lectura)
                   │               ──► Argo CD /api/v1     token de la cuenta local `backstage` (role:readonly)
                   └───────────────► Grafana /api          acceso anónimo de solo lectura (rol Viewer)
```

| Integración | Desarrollo local                                                    | Producción (clúster)                                                  |
| ----------- | ------------------------------------------------------------------- | --------------------------------------------------------------------- |
| Kubernetes  | `kubectl proxy` con el kubeconfig de cada uno (`localKubectlProxy`) | Token que Kubernetes monta en el pod (`authProvider: serviceAccount`) |
| Argo CD     | `ARGOCD_AUTH_TOKEN` en `.env`                                       | `ARGOCD_AUTH_TOKEN` en el Secret `idp-portal`                         |
| Grafana     | Sin credencial (acceso anónimo de solo lectura)                     | Sin credencial (acceso anónimo de solo lectura)                       |

Cada integración usa dos direcciones:

| Variable                            | Para qué                          | Valor por defecto                                                                                                                                                                        |
| ----------------------------------- | --------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ARGOCD_URL`, `GRAFANA_URL`         | Enlaces que abre el navegador     | URL públicas (`https://argocd.idp-tfm.duckdns.org`, `https://grafana.idp-tfm.duckdns.org`)                                                                                               |
| `ARGOCD_API_URL`, `GRAFANA_API_URL` | Destino del _proxy_ del _backend_ | En el clúster, los servicios internos (`http://argocd-server.argocd.svc.cluster.local`, `http://kube-prometheus-stack-grafana.monitoring.svc.cluster.local`); en local, las URL públicas |

El _proxy_ no usa las URL públicas en el clúster porque llevan un certificado de Let's Encrypt
_staging_, que Node.js rechaza (`UNABLE_TO_GET_ISSUER_CERT_LOCALLY`, error 500 en la tarjeta).
Por los servicios internos el tráfico no sale del clúster y no depende del certificado; el pod los
resuelve gracias a `dnsPolicy: ClusterFirstWithHostNet`. En local, por la misma razón, conviene
apuntar `ARGOCD_API_URL` y `GRAFANA_API_URL` a un `kubectl port-forward` (ver `.env.example`).

Sin token de Argo CD, el portal arranca igual y la tarjeta muestra un error de autorización.

El plugin de Kubernetes localiza las cargas por la etiqueta `backstage.io/kubernetes-id=<nombre>`,
que ya ponen todos los `kustomization.yaml` de `idp-gitops`, en el espacio de nombres de
`backstage.io/kubernetes-namespace`. Solo lee los tipos de objeto que muestra la pestaña
(`kubernetes.objectTypes`): ni `configmaps` ni `secrets`.

## Qué necesita de las otras capas

El portal ya está configurado. Falta que existan las credenciales en el clúster:

### Kubernetes: cuenta de servicio del portal (`idp-gitops/apps/idp-portal`)

Hoy el _deployment_ tiene `automountServiceAccountToken: false`. Se necesita una cuenta de
servicio con permisos de lectura en todo el clúster, porque los servicios viven en un espacio de
nombres cada uno (`svc-<nombre>`):

```yaml
# apps/idp-portal/rbac.yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: idp-portal
---
# Read-only access for the Kubernetes tab of the portal. No secrets or configmaps.
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: idp-portal-read
rules:
  - apiGroups: ['']
    resources: [pods, services, events]
    verbs: [get, list, watch]
  - apiGroups: ['']
    resources: [pods/log]
    verbs: [get]
  - apiGroups: [apps]
    resources: [deployments, replicasets, statefulsets, daemonsets]
    verbs: [get, list, watch]
  - apiGroups: [autoscaling]
    resources: [horizontalpodautoscalers]
    verbs: [get, list, watch]
  - apiGroups: [networking.k8s.io]
    resources: [ingresses]
    verbs: [get, list, watch]
  - apiGroups: [batch]
    resources: [jobs, cronjobs]
    verbs: [get, list, watch]
  - apiGroups: [metrics.k8s.io]
    resources: [pods]
    verbs: [get, list]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: idp-portal-read
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: idp-portal-read
subjects:
  - kind: ServiceAccount
    name: idp-portal
    namespace: backstage
```

En `deployment.yaml`: `serviceAccountName: idp-portal` y `automountServiceAccountToken: true`,
y `rbac.yaml` en `resources:` del `kustomization.yaml`. El uso de CPU y memoria sale de
metrics-server, que ya instala `idp-infra` como complemento de EKS.

El _proxy_ de Kubernetes del portal (registros de los pods) usa esta misma cuenta, así que el
ClusterRole es lo que limita lo que se puede hacer desde el portal: solo leer.

### Argo CD: cuenta de solo lectura (`idp-infra`, `platform/main.tf`)

Argo CD no tiene SSO (`dex` desactivado), así que el portal usa una cuenta local con token:

```hcl
configs = {
  cm = {
    "accounts.backstage" = "apiKey"   # token only, no UI login
  }
  rbac = {
    "policy.csv" = "g, backstage, role:readonly"
  }
}
```

El token se genera con `argocd account generate-token --account backstage` y se añade al Secret
`idp-portal` como `ARGOCD_AUTH_TOKEN`. Para que sobreviva a la reconstrucción del clúster sin pasos
manuales, el recurso `argocd_account_token` del proveedor de Terraform `argoproj-labs/argocd` lo
genera en el mismo `apply`.

### Grafana (`kube-prometheus-stack`, I5)

| Dato                 | Valor propuesto                                                                             |
| -------------------- | ------------------------------------------------------------------------------------------- |
| URL                  | `https://grafana.idp-tfm.duckdns.org` (si cambia, `GRAFANA_URL` en el ConfigMap)            |
| Credencial           | Ninguna: Grafana permite acceso anónimo de solo lectura (rol _Viewer_)                      |
| Paneles del servicio | Etiqueta `service:<nombre>` en cada panel, que es lo que busca `grafana/dashboard-selector` |

## Comprobación

1. En local: `kubectl proxy` y los `kubectl port-forward` de Argo CD y Grafana en otras terminales,
   `ARGOCD_AUTH_TOKEN`, `ARGOCD_API_URL` y `GRAFANA_API_URL` en `.env`, y `yarn start`.
2. Ficha de `idp-portal`: la pestaña _Kubernetes_ muestra el _deployment_ `idp-portal` y su pod
   en `backstage`; la tarjeta de Argo CD muestra `Synced` y `Healthy`.
3. Ficha de un servicio creado con la plantilla: además, la tarjeta de Grafana enlaza su panel.
4. Ficha de un componente sin anotaciones (por ejemplo `idp-templates`): no aparece ninguna de
   las tres integraciones.
5. Si una tarjeta falla, el log del _backend_ registra la respuesta del _proxy_ (`401`: falta el
   token o ha caducado; `403`: la cuenta no tiene permisos; `500` con
   `UNABLE_TO_GET_ISSUER_CERT_LOCALLY`: el _proxy_ apunta a una URL pública con certificado
   _staging_).
