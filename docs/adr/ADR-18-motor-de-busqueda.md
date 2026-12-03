# ADR-18: Motor de la búsqueda unificada

**Estado:** Aceptado  
**Fecha:** 2026-11-23  
**Actualizado:** 2026-12-03 (aceptado: en `main` desde el 1 de diciembre y probado en local)  
**Responsable:** Héctor López  
**Proyecto:** Internal Developer Platform (IDP)  
**Fase:** Implementación

## 1. Contexto

El OE4 pide que el portal sea el punto único de acceso a la información de cada servicio. Sin
búsqueda, el desarrollador tiene que saber de antemano en qué componente está lo que busca:
la búsqueda une el catálogo y la documentación de TechDocs en un solo sitio.

Backstage separa la búsqueda en tres piezas: **colectores**, que recorren cada origen
(catálogo, TechDocs); un **motor**, que guarda el índice y resuelve las consultas; y el
_frontend_, que muestra los resultados. Los colectores y el _frontend_ los dan los propios
plugins. Lo que hay que decidir es el motor.

Restricciones del entorno: un único clúster EKS de dos nodos `t3.large`, el portal con una
réplica y su propio PostgreSQL 17 (`idp-gitops/apps/idp-portal`), un catálogo de decenas de
entidades y documentación en español.

## 2. Alternativas consideradas

### Alternativa A. Lunr (en memoria)

**Descripción:** motor por defecto de Backstage cuando no se configura otro. El índice vive en
la memoria del proceso.

**Ventajas:**

- No necesita ni configuración ni infraestructura.

**Desventajas:**

- El índice se pierde en cada reinicio y no se reconstruye hasta que pasan los colectores, de
  modo que tras cada despliegue del portal la búsqueda está vacía durante unos minutos.
- Con más de una réplica, cada una tendría su propio índice.
- Está pensado para desarrollo local, no para un portal desplegado.

### Alternativa B. PostgreSQL

**Descripción:** el módulo `plugin-search-backend-module-pg` guarda el índice en una tabla de
la base de datos del portal y usa la búsqueda de texto completo de PostgreSQL.

**Ventajas:**

- Reutiliza la base de datos que el portal ya tiene: ni servicios nuevos ni credenciales nuevas.
- El índice sobrevive a los reinicios y es compartido por todas las réplicas.
- Viene ya en la aplicación generada con `create-app`.

**Desventajas:**

- El módulo fija el diccionario `english`: no hay lematización en español.
- La relevancia es más simple que la de un motor dedicado.

### Alternativa C. OpenSearch / Elasticsearch

**Descripción:** motor de búsqueda dedicado, desplegado en el clúster o como servicio de AWS
(Amazon OpenSearch Service).

**Ventajas:**

- Mejor relevancia y analizadores por idioma, incluido el español.
- Escala a catálogos grandes.

**Desventajas:**

- Un servicio más que desplegar, asegurar y vigilar, con su propio almacenamiento y
  credenciales.
- En el clúster consume una parte apreciable de la memoria de los dos nodos; como servicio
  gestionado añade coste y depende de permisos de la cuenta de AWS Academy.
- A la escala del prototipo no aporta nada medible.

## 3. Decisión

Se adopta la **alternativa B**: PostgreSQL, con los colectores de catálogo y TechDocs.

- Colector de catálogo: todas las entidades salvo `Location`, cada 5 minutos.
- Colector de TechDocs: la documentación publicada en S3, cada 5 minutos.
- Un módulo del _backend_ (`searchCatalogEntityName`) añade el nombre técnico de cada entidad
  al documento del catálogo, porque el colector solo lo indexa si la entidad no tiene título.
- Puntuación normalizada por longitud (`search.pg.normalization: 2`), para que la ficha de un
  servicio no quede por debajo de las páginas de documentación que lo mencionan.
- Configuración en `app-config.yaml` (`search:`), descrita en [Búsqueda](../busqueda.md).

La frecuencia baja de 10 (valor por defecto) a 5 minutos porque el tiempo que tarda un servicio
recién creado en ser localizable forma parte del recorrido que se evalúa, y reconstruir el
índice de este catálogo cuesta menos de un segundo.

## 4. Consecuencias

### Consecuencias positivas

- No hay contrato nuevo con las capas A y C: el índice usa la base de datos y las credenciales
  que el portal ya tiene, y el colector de TechDocs lee lo que la CI ya publica.
- Un servicio creado desde la plantilla aparece en la búsqueda sin intervención: como máximo
  5 minutos después de su alta en el catálogo, y su documentación 5 minutos después de que la
  CI la publique.
- Si hiciera falta un motor dedicado, la alternativa C se puede adoptar después sin tocar los
  colectores ni el _frontend_: solo cambia el módulo del motor.

### Consecuencias negativas y compromisos

- La búsqueda en español no reconoce variantes de una palabra (`desplegar` frente a
  `despliegue`); sí encuentra palabras completas y prefijos. Se documenta como limitación del
  prototipo.
- Si el portal arrancase contra una base de datos que no sea PostgreSQL ≥ 12, Backstage
  volvería a Lunr sin fallar; el registro lo indica con
  `Postgres search engine is not supported`.

## 5. Validación prevista

1. El registro del _backend_ no muestra `Postgres search engine is not supported` y las tareas
   `search_index_software_catalog` y `search_index_techdocs` terminan con éxito.
2. Un componente dado de alta en el catálogo aparece en la búsqueda sin intervención.
3. Al buscar el nombre de un servicio, su ficha aparece entre los primeros resultados.

Resultado de la prueba en local del 28 de noviembre de 2026 (PR #8 de `idp-portal`): motor
PostgreSQL activo; 20 entidades indexadas, sin las `Location`; un componente nuevo, encontrable
unos 4 minutos después de su alta; y la ficha en el primer o segundo puesto para `idp-portal`,
`idp-templates` y `tasks-api`. Falta repetir el punto 2 en el clúster con un servicio creado
desde la plantilla (`docs/busqueda.md`, apartado "Comprobación").

## 6. Relación con el TFM

- **OE4:** portal como punto único de acceso a la información.
- **Tarea 12** de la capa B y tarjeta **B7** del tablero.
- Apartado **3.3.3** de la memoria y **Anexo B**.
