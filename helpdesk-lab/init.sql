\getenv password APP_PASSWORD
CREATE ROLE desk_app LOGIN PASSWORD :'password';
REVOKE ALL ON DATABASE desk FROM PUBLIC;
GRANT CONNECT ON DATABASE desk TO desk_app;
CREATE TABLE tickets (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    requester varchar(100) NOT NULL,
    device varchar(64) NOT NULL,
    issue varchar(2000) NOT NULL,
    priority text NOT NULL CHECK (priority IN ('low','medium','high','critical')),
    status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','resolved','closed')),
    assignee varchar(100),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX queue_idx ON tickets(status, id DESC);
CREATE TABLE history (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ticket_id bigint NOT NULL REFERENCES tickets(id),
    before_state jsonb,
    after_state jsonb NOT NULL,
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX events_idx ON history(ticket_id, id);
CREATE FUNCTION record_change() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog AS $$
BEGIN
    INSERT INTO public.history(ticket_id, before_state, after_state)
    VALUES (NEW.id, to_jsonb(OLD), to_jsonb(NEW));
    RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION record_change() FROM PUBLIC;
CREATE TRIGGER changes AFTER INSERT OR UPDATE ON tickets
FOR EACH ROW EXECUTE FUNCTION record_change();
GRANT SELECT ON tickets, history TO desk_app;
GRANT INSERT(requester,device,issue,priority),
      UPDATE(status,assignee,priority,updated_at) ON tickets TO desk_app;
