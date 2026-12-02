import { createBackendModule } from '@backstage/backend-plugin-api';
import {
  catalogCollatorExtensionPoint,
  CatalogCollatorEntityTransformer,
  defaultCatalogCollatorEntityTransformer,
} from '@backstage/plugin-search-backend-module-catalog';

type CatalogEntitySearchDocument = ReturnType<
  typeof defaultCatalogCollatorEntityTransformer
> & {
  /** Technical name of the entity (metadata.name). */
  name: string;
};

/**
 * Keeps the default catalog document and adds the entity name to it.
 *
 * The default transformer only indexes metadata.name when the entity has no
 * metadata.title, so an entity such as idp-portal (title "Developer portal")
 * could not be found by its own name. The PostgreSQL engine indexes every text
 * field of the document besides title and text (with a lower weight), so a
 * `name` field is enough: the title and the text shown in the results do not
 * change. TechDocs documents already carry the same `name` field, which the
 * search page uses for its "Entity" filter.
 */
export const catalogEntityNameTransformer: CatalogCollatorEntityTransformer = (
  entity,
): CatalogEntitySearchDocument => ({
  ...defaultCatalogCollatorEntityTransformer(entity),
  name: entity.metadata.name,
});

/** Registers {@link catalogEntityNameTransformer} in the catalog collator. */
export const searchModuleCatalogEntityName = createBackendModule({
  pluginId: 'search',
  moduleId: 'catalog-entity-name',
  register(env) {
    env.registerInit({
      deps: { catalogCollator: catalogCollatorExtensionPoint },
      async init({ catalogCollator }) {
        catalogCollator.setEntityTransformer(catalogEntityNameTransformer);
      },
    });
  },
});
