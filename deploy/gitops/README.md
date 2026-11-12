# Despliegue del portal en el clúster

Manifiestos del portal (Backstage) y de su PostgreSQL para `idp-gitops` (tarea 4). El
portal se despliega igual que cualquier servicio de la plataforma: por GitOps con Argo CD
(ADR-03), con Kustomize y la etiqueta de imagen en `newTag`.

Esta carpeta reproduce la estructura de `idp-gitops`. Para entregarla basta copiar su
contenido en la raíz de ese repositorio mediante una PR:

| Aquí | En `idp-gitops` |
|---|---|
| `apps/idp-portal/` | `apps/idp-portal/` |
| `argocd/applications/idp-portal.yaml` | `argocd/applications/idp-portal.yaml` |

```text
apps/idp-portal/
├── kustomization.yaml   # espacio de nombres backstage, etiquetas e imagen (newTag)
├── configmap.yaml       # ajustes no secretos: APP_BASE_URL, PostgreSQL, TechDocs
├── deployment.yaml      # Backstage: puerto 7007, sondas de salud, usuario 1000
├── service.yaml         # puerto 80 → http (7007)
├── ingress.yaml         # https://portal.idp-tfm.duckdns.org
└── postgres.yaml        # StatefulSet de PostgreSQL 17 con volumen EBS de 5 GiB
```

## Requisitos de `idp-infra`

| Requisito | Para qué |
|---|---|
| Argo CD y la *Application* raíz de `idp-gitops` | Aplica `argocd/applications/idp-portal.yaml` |
| Espacio de nombres `backstage` | La *Application* no lo crea (`CreateNamespace=false`) |
| Secreto `ghcr-pull` en `backstage` | La imagen de GHCR es privada |
| Driver EBS CSI y una StorageClass por defecto | Volumen de PostgreSQL |
| Controlador de Ingress de clase `nginx` | Si es otra clase, cambiar `ingressClassName` |
| Certificado TLS en el Secret `idp-portal-tls` | Por ejemplo, con cert-manager y una anotación en `ingress.yaml` |
| DuckDNS: `portal.idp-tfm.duckdns.org` → IP del balanceador | DuckDNS solo admite registros A: la IP debe ser fija o actualizarse en cada sesión |
| *Bucket* de TechDocs | Su nombre va en `TECHDOCS_S3_BUCKET` (`configmap.yaml`). **Es obligatorio:** sin él, el *backend* no arranca |

## Secretos

No están en Git: se crean en el clúster, en el espacio de nombres `backstage`. Los valores
se comparten por un gestor de contraseñas, nunca por el chat.

**`idp-portal-postgres`**: credenciales de PostgreSQL. El usuario se crea como superusuario
en el primer arranque; Backstage lo necesita así porque crea una base de datos por *plugin*.

```sh
kubectl -n backstage create secret generic idp-portal-postgres \
  --from-literal=POSTGRES_USER=backstage \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -base64 24)"
```

**`idp-portal`**: credenciales de GitHub. Las claves privadas son de varias líneas, así que
se cargan con `--from-file` (no con `--from-env-file`, que solo admite valores de una línea).

| Clave | Origen |
|---|---|
| `AUTH_GITHUB_CLIENT_ID`, `AUTH_GITHUB_CLIENT_SECRET` | OAuth App **de producción** (inicio de sesión) |
| `GITHUB_APP_ID`, `GITHUB_APP_CLIENT_ID`, `GITHUB_APP_CLIENT_SECRET`, `GITHUB_APP_PRIVATE_KEY` | GitHub App `unir-idp-tfm-portal` |
| `GITOPS_APP_ID`, `GITOPS_APP_PRIVATE_KEY` | GitHub App `unir-idp-tfm-gitops` (clave generada para el portal) |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Opcionales: solo si el *pod* no obtiene permisos de lectura sobre el *bucket* por su rol |

```sh
kubectl -n backstage create secret generic idp-portal \
  --from-literal=AUTH_GITHUB_CLIENT_ID=... \
  --from-literal=AUTH_GITHUB_CLIENT_SECRET=... \
  --from-literal=GITHUB_APP_ID=... \
  --from-literal=GITHUB_APP_CLIENT_ID=... \
  --from-literal=GITHUB_APP_CLIENT_SECRET=... \
  --from-file=GITHUB_APP_PRIVATE_KEY=unir-idp-tfm-portal.pem \
  --from-literal=GITOPS_APP_ID=... \
  --from-file=GITOPS_APP_PRIVATE_KEY=unir-idp-tfm-gitops.pem
```

Si los secretos no existen, el *pod* se queda en `CreateContainerConfigError` y Argo CD lo
muestra como *Degraded*. Como el entorno se destruye en cada sesión, hay que volver a
crearlos al levantarlo, salvo que `idp-infra` los gestione desde AWS Secrets Manager.

## Publicar una versión nueva

1. Un *push* a `main` de `idp-portal` publica `ghcr.io/unir-idp-tfm/idp-portal:sha-<commit>`
   (workflow `Image`).
2. Se cambia `newTag` en `idp-gitops/apps/idp-portal/kustomization.yaml` con el *commit*
   `chore(idp-portal): deploy sha-<commit>`. De momento con una PR; más adelante, con el
   mismo trabajo `deploy` que usa `svc-tasks-api`.
3. Argo CD sincroniza el cambio.

Para volver a la versión anterior, `git revert` del *commit* de despliegue en `idp-gitops`.

## Comprobar el despliegue

```sh
kubectl -n backstage get pods                       # idp-portal y idp-portal-postgres-0 en Running
kubectl -n backstage logs deploy/idp-portal | grep -iE 'error|listening'
```

- `https://portal.idp-tfm.duckdns.org` abre con un certificado válido.
- El inicio de sesión con GitHub funciona para los miembros de `unir-idp-tfm` y rechaza al resto.
- El catálogo muestra los usuarios y equipos de la organización y la plantilla `nextjs-web`.

Avisos esperados en el registro, sin efecto por ahora: *kubernetes config is missing*
(*plugin* de Kubernetes pendiente en B6) y *events backend not found*.

## Datos y sesiones de AWS Academy

Al destruir el entorno se pierde el volumen de PostgreSQL. El catálogo se reconstruye desde
GitHub en menos de un minuto; se pierden el historial del *scaffolder* y los ajustes de los
usuarios. La URL de retorno de la OAuth App no cambia entre sesiones porque el nombre de
DuckDNS es fijo.
