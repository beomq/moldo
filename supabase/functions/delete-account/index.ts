import { deleteAccount } from '../_shared/handlers.ts';

Deno.serve((request) => deleteAccount(request, (name) => Deno.env.get(name)));
