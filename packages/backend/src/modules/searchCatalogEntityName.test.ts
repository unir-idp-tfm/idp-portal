import { Entity } from '@backstage/catalog-model';
import { defaultCatalogCollatorEntityTransformer } from '@backstage/plugin-search-backend-module-catalog';
import { catalogEntityNameTransformer } from './searchCatalogEntityName';

const entity = (metadata: Entity['metadata']): Entity => ({
  apiVersion: 'backstage.io/v1alpha1',
  kind: 'Component',
  metadata,
  spec: { type: 'website', lifecycle: 'experimental', owner: 'group:portal' },
});

describe('catalogEntityNameTransformer', () => {
  it('adds the name of an entity that has a title', () => {
    const portal = entity({
      name: 'idp-portal',
      title: 'Developer portal',
      description: 'Developer portal of the internal developer platform',
    });

    expect(catalogEntityNameTransformer(portal)).toEqual({
      ...defaultCatalogCollatorEntityTransformer(portal),
      name: 'idp-portal',
    });
  });

  it('keeps the title and text shown in the results', () => {
    const portal = entity({ name: 'idp-portal', title: 'Developer portal' });

    expect(catalogEntityNameTransformer(portal)).toMatchObject({
      title: 'Developer portal',
      text: '',
    });
  });

  it('adds the name of an entity without a title as well', () => {
    const service = entity({ name: 'tasks-api' });

    expect(catalogEntityNameTransformer(service)).toMatchObject({
      title: 'tasks-api',
      name: 'tasks-api',
    });
  });
});
