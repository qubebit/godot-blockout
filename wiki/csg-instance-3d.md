# CSGInstance3D

`CSGInstance3D` automatically converts CSG shapes into a real mesh when you finish editing them. Any original CSG shapes are kept so you can go back and edit them at any time.

## Workflow

1. Add a `CSGInstance3D`, then add a CSG node as its child, such as a `CSGBox3D` or `CSGCombiner3D`.
2. Press `Ctrl+E` (`Cmd+E` on macOS) to enter edit mode. You can also use the **Edit Mode** button in the toolbar.
3. Edit the CSG nodes, then exit edit mode. The mesh is updated and the CSG nodes are hidden.
4. To add collision to the mesh, turn on **Generate Collision** on the `CSGInstance3D`.

If you already have CSG nodes in your scene, select them and press **Convert to CSGInstance3D** in the toolbar. If you select several, they are combined into one `CSGInstance3D`.

Generated meshes work with `LightmapGI`. A smaller **Lightmap Texel Size** gives more detailed lighting but larger lightmaps.
