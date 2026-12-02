# ADR-XX: Motor de la búsqueda unificada

**Estado:** Propuesto  
**Fecha:** 2026-11-23  
**Responsable:** Héctor  
**Proyecto:** Internal Developer Platform (IDP)  
**Fase:** Implementación

> El número se asignará cuando el equipo cierre el índice único de ADR.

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

**Ventajas:** no necesita ni configuración ni infraestructura.

**Desventajas:** el índice se pierde en cada reinicio y no se reconstruye hasta que pasan los
colectores, de modo que tras cada despliegue del portal la búsqueda está vacía durante unos
minutos. Con más de una réplica, cada una tendría su propio índice. Está pensado para
desarrollo local, no para un portal desplegado.

### Alternativa B. PostgreSQL

**Descripción:** el módulo `plugin-search-backend-module-pg` guarda el índice en una tabla de
la base de datos del portal y usa la búsqueda de texto completo de PostgreSQL.

**Ventajas:** reutiliza la base de datos que el portal ya tiene: ni servicios nuevos ni
credenciales nuevas. El índice sobrevive a los reinicios y es compartido por todas las
réplicas. Viene ya en la aplicación generada con `create-app`.

**Desventajas:** el módulo fija el diccionario `english`: no hay lematización en español. La
relevancia es más simple que la de un motor dedicado.

### Alternativa C. OpenSearch / Elasticsearch

**Descripción:** motor de búsqueda dedicado, desplegado en el clúster o como servicio de AWS
(Amazon OpenSearch Service).

**Ventajas:** mejor relevancia, analizadores por idioma (incluido el español), escala a
catálogos grandes.

**Desventajas:** un servicio más que desplegar, asegurar y vigilar, con su propio
almacenamiento y credenciales. En el clúster consume una parte apreciable de la memoria de los
dos nodos; como servicio gestionado añade coste y depende de permisos de la cuenta de AWS
Academy. A la escala del prototipo no aporta nada medible.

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

- No hay contrato nuevo con las capas A y C: el índice usa la base de datos y las credenciales
  que el portal ya tiene, y el colector de TechDocs lee lo que la CI ya publica.
- Un servicio creado desde la plantilla aparece en la búsqueda sin intervención: como máximo
  5 minutos después de su alta en el catálogo, y su documentación 5 minutos después de que la
  CI la publique.
- La búsqueda en español no reconoce variantes de una palabra (`desplegar` frente a
  `despliegue`); sí encuentra palabras completas y prefijos. Se documenta como limitación del
  prototipo. Si hiciera falta, la alternativa C se puede adoptar después sin tocar los
  colectores ni el _frontend_: solo cambia el módulo del motor.
- Si el portal arrancase contra una base de datos que no sea PostgreSQL ≥ 12, Backstage
  volvería a Lunr sin fallar; el registro lo indica con `Postgres search engine is not
supported`.
