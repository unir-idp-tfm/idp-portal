# ADR-XX: Generación y almacenamiento de TechDocs

**Estado:** Propuesto  
**Fecha:** 2026-11-08  
**Responsable:** Héctor  
**Proyecto:** Internal Developer Platform (IDP)  
**Fase:** Implementación

> El número se asignará cuando el equipo cierre el índice único de ADR.

## 1. Contexto

El OE4 exige que la documentación de cada servicio se consulte desde su ficha en el portal
(TechDocs). La documentación se escribe en Markdown dentro del repositorio del servicio
(`mkdocs.yml` y `docs/`), y la plantilla del _golden path_ la genera desde el primer _commit_.

Hay que decidir dos cosas: **quién convierte** ese Markdown en un sitio HTML (_builder_) y
**dónde se guarda** el resultado (_publisher_). Backstage admite dos modelos:

- **Básico:** el propio portal genera la documentación la primera vez que alguien la abre y la
  guarda en su disco o en un almacenamiento externo.
- **Recomendado para producción:** la integración continua de cada repositorio genera la
  documentación y la sube a un almacenamiento externo; el portal solo la lee.

Restricciones del entorno: el portal corre en un _pod_ sin demonio de Docker; la cuenta de AWS
Academy no permite crear roles IAM, el proveedor OIDC e IRSA están sin comprobar, y las
credenciales del laboratorio caducan con cada sesión (ver `idp-infra`, ADR-05 y ADR-07).

## 2. Alternativas consideradas

### Alternativa A. Generación en el portal, disco efímero del _pod_

**Ventajas:** no depende de la infraestructura ni de la CI; la documentación se reconstruye
siempre desde Git.

**Desventajas:** el portal necesita MkDocs en su imagen y ejecuta código de los repositorios
documentados; tras cada reinicio la primera visita a cada documento tarda unos segundos; la
generación compite por CPU con el portal en un clúster pequeño.

### Alternativa B. Generación en el portal, disco persistente (PVC)

**Ventajas:** igual que A, pero la documentación sobrevive a los reinicios.

**Desventajas:** añade un volumen EBS (driver CSI sin comprobar en la cuenta) y ata el
_pod_ a una zona de disponibilidad. Mantiene los inconvenientes de seguridad y CPU de A.

### Alternativa C. Generación en el portal, publicación en S3

**Ventajas:** almacenamiento duradero y compartido.

**Desventajas:** mantiene la generación dentro del portal y además necesita credenciales de
escritura en el _pod_.

### Alternativa D. Generación en la CI, publicación en S3

**Descripción:** cada repositorio genera su documentación con `techdocs-cli` en GitHub Actions y
la publica en un _bucket_ de S3. El portal se configura con `techdocs.builder: external` y solo
lee del _bucket_.

**Ventajas:**

- Es el modelo que la documentación de Backstage recomienda para producción.
- El portal no ejecuta MkDocs ni código de terceros: la imagen es más pequeña y el _pod_ solo
  necesita permiso de lectura.
- Los errores de documentación aparecen en la CI del servicio, junto a su _commit_, y en los
  _pull requests_ se comprueba que la documentación compila.
- La documentación sobrevive a reinicios del portal.

**Desventajas:**

- Depende de la capa A (_bucket_ y permisos) y modifica el workflow de la plantilla, que es
  contrato con la capa C.
- En AWS Academy, sin roles OIDC, la CI tiene que usar credenciales del laboratorio guardadas
  como secretos de la organización, que caducan con cada sesión.

## 3. Decisión

Se adopta la **alternativa D**: generación en GitHub Actions con `techdocs-cli` y publicación
en un _bucket_ de S3 en `us-east-1`.

- Versiones fijadas: `@techdocs/cli@1.13.0` y `mkdocs-techdocs-core==1.7.1`.
- Credenciales de la CI: rol asumible por OIDC si la cuenta lo permite
  (`TECHDOCS_AWS_ROLE_ARN`); si no, secretos `AWS_*` de la organización. El workflow admite
  ambos sin cambios.
- Credenciales del portal: cadena por defecto del SDK de AWS; no aparecen en la configuración.
- Si el _bucket_ no está configurado, la CI genera la documentación pero no la publica, y no
  bloquea el despliegue del servicio: el trabajo `docs` es independiente de `image` y `deploy`.

## 4. Consecuencias

- **Contrato con la capa A (Josian):** crear el _bucket_ (privado y cifrado, con
  `terraform_data` y la AWS CLI, como el del estado de Terraform), dar escritura a la CI y
  lectura al _pod_ del portal, y definir las variables y secretos de la organización listados
  en [TechDocs](../techdocs.md).
- **Contrato con la capa C (Moisés):** el `ci.yml` de la plantilla gana un trabajo `docs`,
  independiente de los de imagen y despliegue.
- Con credenciales del laboratorio, hay que actualizar los secretos `AWS_*` al empezar cada
  sesión, igual que el resto de recursos de AWS Academy. Se documenta como limitación del
  prototipo.
- Para el desarrollo local se mantiene el modelo básico (generación bajo demanda con Docker),
  que no necesita AWS.
