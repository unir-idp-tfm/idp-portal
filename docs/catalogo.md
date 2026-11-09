# Catálogo de software

El catálogo reúne en el portal qué software tiene la plataforma, quién es responsable de cada
pieza y de qué depende. No se mantiene a mano en el portal: cada entidad sale de una de estas
dos fuentes, que el portal vuelve a leer cada 30 minutos.

| Fuente                                             | Qué aporta                            | Configuración                 |
| -------------------------------------------------- | ------------------------------------- | ----------------------------- |
| Organización de GitHub `unir-idp-tfm`              | Usuarios (`User`) y equipos (`Group`) | `catalog.providers.githubOrg` |
| `catalog-info.yaml` en la raíz de cada repositorio | Componentes, APIs, sistemas, recursos | `catalog.providers.github`    |

Un repositorio nuevo de la organización con `catalog-info.yaml` en `main` aparece en el catálogo
sin registrarlo. Los creados desde una plantilla además se registran al momento con la acción
`catalog:register`, sin esperar al siguiente ciclo de descubrimiento.

## Equipos

Los equipos son _teams_ de la organización de GitHub; el portal los importa con sus miembros.
No se definen equipos en ningún `catalog-info.yaml` (las reglas del catálogo no admiten `Group`
ni `User` desde un repositorio), así que solo hay una fuente de verdad.

| Equipo (`group:default/…`)    | Miembros                | Capa                         |
| ----------------------------- | ----------------------- | ---------------------------- |
| `idp-team`                    | los tres                | Plataforma completa          |
| `infra` (hijo de idp-team)    | Josian (`jfstar`)       | A · Infraestructura y acceso |
| `portal` (hijo de idp-team)   | Héctor (`daniel130300`) | B · Portal y plantillas      |
| `delivery` (hijo de idp-team) | Moisés (`MoiA94`)       | C · Entrega y observabilidad |

## Modelo

```text
System idp  (idp-team)
├── Component idp-portal     (portal)   ──dependsOn──► portal-db, techdocs-bucket, eks-cluster
├── Component idp-templates  (portal)
├── Component idp-infra      (infra)
├── Component argocd         (infra)    ──dependsOn──► eks-cluster, idp-gitops
├── Component idp-gitops     (delivery)
├── Resource  portal-db          (portal)    PostgreSQL del portal
├── Resource  techdocs-bucket    (portal)    S3 con los sitios de TechDocs
└── Resource  eks-cluster        (infra)     Amazon EKS

System tasks  (delivery)
├── Component tasks-api  (delivery)  ──providesApi──► API tasks-api (OpenAPI)
│                                    ──dependsOn────► eks-cluster
└── API tasks-api        (delivery)
```

Cada entidad se declara en el repositorio de quien la mantiene:

| Repositorio     | Entidades que declara                                                                  |
| --------------- | -------------------------------------------------------------------------------------- |
| `idp-portal`    | `System:idp`, `Component:idp-portal`, `Resource:portal-db`, `Resource:techdocs-bucket` |
| `idp-templates` | `Component:idp-templates`, `Location` con las plantillas                               |
| `idp-infra`     | `Component:idp-infra`, `Resource:eks-cluster`, `Component:argocd`                      |
| `idp-gitops`    | `Component:idp-gitops`                                                                 |
| `svc-tasks-api` | `System:tasks`, `Component:tasks-api`, `API:tasks-api`                                 |
| `svc-<nombre>`  | `Component:<nombre>`, generado por la plantilla                                        |

## Convenciones de un `catalog-info.yaml`

- **Propietario:** siempre un equipo (`group:default/<equipo>`), nunca una persona. Si alguien
  deja el proyecto, su software no se queda sin responsable.
- **Sistema:** todo componente, API y recurso indica `spec.system`.
- **Dependencias:** `dependsOn` para recursos y componentes de los que depende en ejecución;
  `providesApis` y `consumesApis` para contratos entre servicios.
- **Anotaciones de un servicio desplegado** (contrato con la capa C):

  | Anotación                    | Para qué                                     |
  | ---------------------------- | -------------------------------------------- |
  | `github.com/project-slug`    | Enlaces al repositorio, CI y _pull requests_ |
  | `backstage.io/techdocs-ref`  | Pestaña _Docs_ (TechDocs)                    |
  | `backstage.io/kubernetes-id` | Pestaña _Kubernetes_                         |
  | `argocd/app-name`            | Estado de sincronización en Argo CD          |
  | `grafana/dashboard-selector` | Paneles de Grafana del servicio              |

## Comprobar el descubrimiento

1. En el portal, **Catálogo → Kind: Group** muestra los cuatro equipos con sus miembros.
2. **Catálogo → Kind: Location** muestra una ubicación `generated-…` por cada repositorio con
   `catalog-info.yaml`.
3. La ficha de `tasks-api` muestra como propietario `delivery`, el sistema `tasks`, la API que
   ofrece y la dependencia de `eks-cluster` en la pestaña de relaciones.
4. Si un repositorio no aparece, el log del backend registra el motivo
   (`plugin-catalog-backend-module-logs`): fichero mal formado, tipo de entidad no permitido o
   referencia a una entidad inexistente.
