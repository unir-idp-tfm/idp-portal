# ADR-01: Backstage como portal de desarrolladores

**Estado:** Aceptado  
**Fecha:** 2026-09-20  
**Actualizado:** 2026-12-03 (redactado a partir de la decisión de equipo del 20/09/2026, tarjeta INF-09)  
**Responsable:** Héctor López  
**Proyecto:** Internal Developer Platform (IDP)  
**Fase:** Preparación

## 1. Contexto

El OE4 pide un portal de desarrolladores con catálogo de software, documentación técnica y
plantillas que materialicen al menos un _golden path_. Es la pieza con la que el desarrollador
interactúa con la plataforma: desde ella crea un servicio, consulta su documentación y ve su
estado de despliegue y sus métricas.

El alcance del trabajo establece que no se desarrollan herramientas desde cero, sino que se
integran herramientas de código abierto y se documentan las decisiones. La plataforma, además,
debe poder reconstruirse desde su código, de modo que el portal tiene que desplegarse en el
propio clúster con el mismo flujo GitOps que el resto.

## 2. Alternativas consideradas

### Alternativa A. Portal propio

**Descripción:** una aplicación web desarrollada por el equipo que reúna el catálogo, la
documentación y la creación de servicios.

**Ventajas:**

- Control total sobre las funciones y la interfaz.

**Desventajas:**

- Contradice el alcance: habría que construir desde cero catálogo, plantillas y documentación.
- El tiempo se iría en el portal y no en la integración, que es lo que se evalúa.

### Alternativa B. Portal comercial como servicio (Port, Cortex, OpsLevel)

**Descripción:** productos que ofrecen catálogo, acciones de autoservicio y cuadros de
madurez como servicio gestionado por el proveedor.

**Ventajas:**

- Funcionan sin desarrollo ni operación propios.

**Desventajas:**

- Son productos propietarios que se ejecutan fuera de la infraestructura del proyecto, así que
  el portal no se reconstruye desde el código de la plataforma.
- Sus funciones y su coste dependen del plan contratado.

### Alternativa C. Distribución comercial de Backstage (Red Hat Developer Hub)

**Descripción:** producto de Red Hat basado en Backstage, con plugins integrados y soporte.

**Ventajas:**

- Incluye un conjunto de plugins ya integrado y soporte del fabricante.

**Desventajas:**

- Requiere una suscripción.
- Las capacidades de base son las de Backstage, y la versión queda ligada a la de la
  distribución.

### Alternativa D. Backstage

**Descripción:** marco de código abierto (licencia Apache 2.0) para construir portales de
desarrolladores, creado por Spotify y proyecto de la CNCF. Trae de base el catálogo de software,
las plantillas del _scaffolder_ y TechDocs, y se amplía con plugins.

**Ventajas:**

- Cubre con sus funciones de base las tres capacidades que pide el OE4.
- Hay plugins de código abierto para Kubernetes, Argo CD y Grafana, que muestran en la ficha del
  servicio su estado de despliegue y sus métricas.
- Al ser un proyecto de la CNCF, su gobierno no depende de un único fabricante.
- Se despliega en el propio clúster, como el resto de la plataforma.

**Desventajas:**

- Es un marco, no un producto: la aplicación generada se versiona, se compila y se mantiene.
- El nuevo sistema de _frontend_ es el predeterminado desde la versión 1.49.0, y buena parte de
  la documentación y de los plugins describe todavía la arquitectura anterior.
- Consume más recursos que un portal estático: necesita su propio PostgreSQL.

## 3. Decisión

Se adopta **Backstage** como portal de desarrolladores.

- La aplicación se crea con `@backstage/create-app` y se versiona entera en `idp-portal`. Se
  personaliza con plugins y configuración, sin parchear sus dependencias.
- La versión de Backstage se fija en `backstage.json` (1.56.0 a 3 de diciembre de 2026), y las de
  los plugins en `package.json`. Antes de integrar un plugin se comprueba que es compatible con
  el nuevo sistema de _frontend_.
- El portal usa PostgreSQL, para que el catálogo y el índice de búsqueda sobrevivan a los
  reinicios.
- La imagen se publica en GHCR y se despliega en el clúster con Argo CD desde
  `idp-gitops/apps/idp-portal/`, como cualquier otro servicio.

## 4. Consecuencias

### Consecuencias positivas

- El catálogo, las plantillas y TechDocs no se desarrollan: se configuran.
- La ficha de cada servicio reúne su documentación, su estado en Kubernetes y Argo CD y sus
  paneles de Grafana, con plugins existentes.
- Todo el portal es código del repositorio y se despliega con el mismo flujo que los servicios.

### Consecuencias negativas y compromisos

- Hay que mantener la aplicación: actualizar Backstage y sus plugins y comprobar su
  compatibilidad en cada actualización.
- Las plantillas de `idp-templates` dependen de la versión del portal y pueden desincronizarse
  (ADR-04), por eso se fija la versión con la que se prueban.
- El portal y su PostgreSQL ocupan recursos de los dos nodos del clúster.

## 5. Validación prevista

1. El portal está desplegado en el clúster y responde en `https://portal.idp-tfm.duckdns.org`.
2. Desde una plantilla se crea un servicio con su repositorio, su CI, sus manifiestos y su
   documentación, sin editar YAML a mano.
3. El componente aparece en el catálogo, su documentación en TechDocs y su estado y sus métricas
   en la ficha.

Estado a 3 de diciembre de 2026: el portal está desplegado con Argo CD; los servicios
`svc-nextjs-app-test-*` se crearon desde la plantilla; las integraciones de Kubernetes, Argo CD y
Grafana (tarjeta B6) y la búsqueda (ADR-18) están en `main`. La documentación en producción
depende del ADR-17.

## 6. Relación con el TFM

- **OE4:** portal de desarrolladores con catálogo, TechDocs y plantillas.
- **Tareas 1 a 13** de la capa B.
- Decisión cerrada del equipo del 20/09/2026; apartado **3.3.3** de la memoria y **Anexo B**.
- ADR-16, ADR-17, ADR-18 y ADR-19, que concretan cómo se configura el portal.
