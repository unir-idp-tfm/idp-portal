# Búsqueda

Un único buscador cubre el catálogo de software y la documentación de TechDocs. Desde él se
llega a la ficha de un servicio, a su documentación o a la página concreta de un documento sin
saber de antemano en qué repositorio está.

## Dónde se busca

- **Página principal:** la barra de búsqueda ocupa la primera fila (_widget_
  `HomePageSearchBar`). Al pulsar Intro abre `/search` con el término.
- **Barra lateral:** la entrada _Search_ abre un buscador modal desde cualquier página.
- **Página de resultados (`/search`):** filtra por tipo de resultado (_Software Catalog_ o
  _Documentation_), por entidad documentada, por tipo de entidad y por ciclo de vida.

## Cómo funciona

```text
catálogo (entidades) ──► colector software-catalog ─┐
                                                     ├─► índice en PostgreSQL ──► /api/search
S3 / TechDocs (search_index.json) ──► colector techdocs ┘    (base de datos del portal)
```

Cada colector es una tarea programada del _backend_ que recorre su origen y **sustituye** el
índice de su tipo. No hay indexación incremental: cada pasada reconstruye el tipo completo, lo
que en un catálogo de decenas de entidades cuesta menos de un segundo.

| Pieza    | Paquete                                                   | Qué hace                                                    |
| -------- | --------------------------------------------------------- | ----------------------------------------------------------- |
| Backend  | `@backstage/plugin-search-backend`                        | API de consulta, con los permisos del catálogo              |
| Motor    | `@backstage/plugin-search-backend-module-pg`              | Guarda el índice en PostgreSQL (búsqueda de texto completo) |
| Catálogo | `@backstage/plugin-search-backend-module-catalog`         | Indexa título, descripción, tipo, propietario...            |
| Nombre   | `packages/backend/src/modules/searchCatalogEntityName.ts` | Añade el nombre técnico de cada entidad (ver abajo)         |
| TechDocs | `@backstage/plugin-search-backend-module-techdocs`        | Indexa cada página de la documentación publicada            |
| Frontend | `@backstage/plugin-search`                                | Página `/search`, modal y _widget_ de la página principal   |

El _frontend_ no tiene código propio: los plugins de catálogo y TechDocs aportan su forma de
mostrar los resultados y el nuevo sistema de _frontend_ los descubre solos. La elección del
motor está justificada en el [ADR de búsqueda](adr/ADR-XX-motor-de-busqueda.md).

### Búsqueda por nombre técnico

El colector de catálogo indexa el `title` de cada entidad y solo usa `metadata.name` cuando no
hay título. Así, `idp-portal` (título _Developer portal_) no aparecía al buscar `idp-portal`.
El módulo `searchCatalogEntityName` del _backend_ conserva el documento por defecto y le añade
un campo `name` con el nombre técnico: el título y el texto que se muestran no cambian, y
`name` es el mismo campo que ya llevan los documentos de TechDocs para el filtro _Entity_.

### Orden de los resultados

PostgreSQL puntúa cada documento con `ts_rank_cd`, que por defecto favorece a los documentos
largos que repiten el término. Una página de documentación que menciona `idp-portal` veinte
veces quedaba por encima de la ficha de `idp-portal` (puesto 25 de 28). Con
`search.pg.normalization: 2` la puntuación se divide por la longitud del documento:

| Búsqueda        | Ficha del catálogo, sin normalizar | Con `normalization: 2`                    |
| --------------- | ---------------------------------- | ----------------------------------------- |
| `idp-portal`    | 25.º de 28                         | 2.º (tras la portada de su documentación) |
| `idp-templates` | 3.º de 3                           | 1.º                                       |
| `tasks-api`     | 3.º de 4                           | 1.º                                       |

En la documentación pasa lo mismo: salen antes las secciones concretas que las páginas largas
completas. Se probaron también los valores 1, 4, 8, 16 y 32; ninguno dejaba las tres fichas
arriba a la vez.

## Qué se indexa

- **Catálogo:** todas las entidades de tipo `Component`, `API`, `System`, `Resource`,
  `Template`, `Group` y `User`. Las `Location` se excluyen: son detalle interno del
  descubrimiento y solo meterían ruido en los resultados.
- **Documentación:** las entidades con la anotación `backstage.io/techdocs-ref` cuya
  documentación ya está publicada. El colector lee el `search/search_index.json` que MkDocs
  genera junto al sitio, así que no hace falta configurar nada en cada repositorio.

La configuración está en `app-config.yaml`, bajo `search:`.

## Cuándo aparece un servicio nuevo

Ninguno de los dos pasos requiere intervención: basta con crear el servicio desde la plantilla.

| Resultado            | Llega al índice cuando...                                                         | Retraso máximo |
| -------------------- | --------------------------------------------------------------------------------- | -------------- |
| Ficha del componente | `catalog:register` lo da de alta (último paso de la plantilla) y pasa el colector | ~5 min         |
| Su documentación     | el trabajo `docs` de su CI la publica en S3 y pasa el colector                    | CI + ~5 min    |

Los dos colectores se ejecutan cada 5 minutos (por defecto, 10). En un portal de este tamaño
la diferencia de carga es despreciable y el tiempo que tarda un servicio en ser localizable
entra en la evaluación.

### Comprobación

1. Crear un servicio desde la plantilla (por ejemplo, `search-check`) y no tocar nada más.
2. Esperar a que el trabajo `docs` de su CI termine en verde.
3. Pasados 5 minutos, buscar `search-check` en la página principal:
   - aparece un resultado de _Software Catalog_ que lleva a su ficha;
   - con el filtro _Documentation_, aparece al menos su página `index`.
4. Buscar una palabra que solo esté en su `docs/index.md`: debe salir esa página.

Si algo falla, los registros del _pod_ dicen qué tarea se ejecutó y cómo terminó:

```sh
kubectl logs -n backstage deploy/idp-portal | grep -i "collating documents"
# ... Collating documents for software-catalog succeeded
# ... Collating documents for techdocs succeeded
```

## Limitaciones conocidas

- **Idioma.** El motor de PostgreSQL usa el diccionario `english` de forma fija. Se encuentran
  las palabras completas y los prefijos (`despl` encuentra `despliegue`), pero no hay
  lematización en español: `desplegar` no encuentra `despliegue`, y palabras vacías como `de`
  o `la` no se descartan.
- **Índice sin borrados inmediatos.** Una entidad eliminada del catálogo sigue apareciendo
  hasta la siguiente pasada del colector.
- **Pasadas vacías.** Si un colector no recibe ningún documento, el índice anterior se conserva
  (aviso `indexer received 0 documents`). Es lo esperado en local mientras no se haya abierto
  ninguna documentación.
- **Desarrollo local.** TechDocs genera la documentación bajo demanda; hasta que no se abre la
  pestaña _Docs_ de un componente, su documentación no existe y no se puede buscar.

## Problemas habituales

| Síntoma                                                       | Causa probable                                                                                                     |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| La página de búsqueda no devuelve nada, ni siquiera el portal | El colector aún no ha pasado tras el arranque (30 s el catálogo, 60 s TechDocs) o ha fallado: ver registros        |
| Registro `Postgres search engine is not supported`            | La base de datos no es PostgreSQL ≥ 12: el portal ha caído a Lunr, un índice en memoria que se pierde al reiniciar |
| El servicio aparece en el catálogo pero no en la búsqueda     | No han pasado 5 minutos desde el alta                                                                              |
| La ficha aparece, pero no su documentación                    | La CI no ha publicado la documentación todavía (ver [TechDocs](techdocs.md))                                       |
| Aviso `Index for techdocs was not replaced`                   | Ninguna entidad tiene documentación publicada; en local, abrir antes alguna pestaña _Docs_                         |
