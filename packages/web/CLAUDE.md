# packages/web

- `src/components/ui` es generado por shadcn-vue/reka-ui: no editar a mano salvo necesidad, usar el CLI de shadcn-vue.
- `src/lib/trpc.ts` crea el cliente tRPC tipado contra `@mitarasca/api/router` (solo tipos) apuntando a `/trpc` relativo. En dev, `vite.config.ts` hace proxy de `/trpc` → `http://localhost:3787` (la api), evitando CORS.
- Gotcha: `vue-router` reutiliza la instancia de componente entre rutas con el mismo `view`; el deep-link por query params debe leerse con un `watch` sobre la ruta, no en `onMounted` (que no se vuelve a disparar).
- Gotcha: `Input` de shadcn-vue no acepta `null` como `modelValue`; usar `undefined` o `""`.
