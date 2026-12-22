import { linkProvider } from '../_shared/handlers.ts';

Deno.serve((request) => linkProvider(request, (name) => Deno.env.get(name)));
