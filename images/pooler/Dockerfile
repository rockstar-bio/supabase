# Supavisor connection pooler with the upstream tenant bootstrap script baked in.
FROM supabase/supavisor:2.10.2

COPY upstream/volumes/pooler/pooler.exs /etc/pooler/pooler.exs
COPY images/pooler/start.sh /start.sh

CMD ["/bin/sh", "/start.sh"]
