# idp-portal

Portal de desarrolladores de la Internal Developer Platform, construido con
[Backstage](https://backstage.io). Reúne en un único sitio el catálogo de software, las
plantillas del _golden path_ y la documentación técnica de cada servicio.

|                 |                                                                             |
| --------------- | --------------------------------------------------------------------------- |
| **Repositorio** | [unir-idp-tfm/idp-portal](https://github.com/unir-idp-tfm/idp-portal)       |
| **Plantillas**  | [unir-idp-tfm/idp-templates](https://github.com/unir-idp-tfm/idp-templates) |
| **Imagen**      | `ghcr.io/unir-idp-tfm/idp-portal`                                           |
| **Responsable** | Héctor (capa B)                                                             |

## Qué ofrece

- **Catálogo de software:** componentes, APIs, recursos, usuarios y equipos de la organización
  `unir-idp-tfm`, descubiertos automáticamente. Modelo y convenciones: [Catálogo](catalogo.md).
- **Búsqueda:** un único buscador sobre el catálogo y la documentación, desde la página
  principal. Qué se indexa y cuándo: [Búsqueda](busqueda.md).
- **Plantillas:** crean un servicio nuevo con código, `Dockerfile`, integración continua,
  manifiestos, `catalog-info.yaml` y documentación.
- **TechDocs:** la documentación de cada componente, escrita en Markdown junto al código.
  Cómo se genera y publica: [TechDocs](techdocs.md).
- **Ficha del servicio:** estado de los pods en Kubernetes, sincronización en Argo CD y paneles
  de Grafana, sin salir del portal. Configuración y requisitos: [Integraciones](integraciones.md).

## Acceso

Solo pueden entrar los miembros de la organización de GitHub `unir-idp-tfm`, mediante OAuth de
GitHub. Las credenciales del portal se inyectan como variables de entorno y nunca se guardan
en el repositorio.

## Desarrollo local

```sh
cp .env.example .env   # rellenar los valores
yarn install
yarn start
```

En local, TechDocs genera la documentación bajo demanda dentro de un contenedor, así que hace
falta Docker.
