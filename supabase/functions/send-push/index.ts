import { sendPush } from '../_shared/handlers.ts';

Deno.serve((request) => sendPush(request, (name) => Deno.env.get(name)));
