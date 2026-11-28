-- Appointment-specific consent for the legacy single-shop checkout. This
-- migration installs no sender, schedule, credentials or enabled mode.
create schema legacy_booking_sms;
revoke all on schema legacy_booking_sms from public, anon, authenticated;
grant usage on schema legacy_booking_sms to service_role;

create table legacy_booking_sms.appointments (
  booking_id uuid primary key references public.bookings(id) on delete cascade,
  phone text not null,
  consent_version text not null check (consent_version = 'legacy-appointment-v1'),
  consent_at timestamptz not null,
  checkout_at timestamptz not null,
  requested_start timestamptz not null
);
create index legacy_booking_sms_appointment_phone on legacy_booking_sms.appointments (phone);

create table legacy_booking_sms.suppressions (
  phone text primary key,
  stopped_at timestamptz,
  started_at timestamptz,
  renew_after timestamptz
);

alter table legacy_booking_sms.appointments enable row level security;
alter table legacy_booking_sms.suppressions enable row level security;
grant select, insert on legacy_booking_sms.appointments to service_role;
grant select on legacy_booking_sms.suppressions to service_role;

create function legacy_booking_sms.us_phone(input text)
returns text language sql immutable strict set search_path = ''
as $$
  select case
    when input !~ '^[+0-9(). -]+$' then null
    when compact ~ '^[2-9][0-9]{2}[2-9][0-9]{6}$' then '+1' || compact
    when compact ~ '^1[2-9][0-9]{2}[2-9][0-9]{6}$' then '+' || compact
    when compact ~ '^[+]1[2-9][0-9]{2}[2-9][0-9]{6}$' then compact
  end
  from (select pg_catalog.regexp_replace(input, '[(). -]', '', 'g') as compact) n;
$$;

create function legacy_booking_sms.lock_phone(recipient text)
returns void language sql strict set search_path = ''
as $$
  select pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('legacy-booking-sms:' || recipient, 0));
$$;

create function legacy_booking_sms.phone_allows_consent(
  recipient text, checkout_at timestamptz, consent_at timestamptz
)
returns boolean language sql stable set search_path = ''
as $$
  select recipient is not null and checkout_at is not null and consent_at is not null
    and not exists (
      select 1 from legacy_booking_sms.suppressions s
      where s.phone = recipient and (
        (s.stopped_at is not null and (s.started_at is null or s.stopped_at >= s.started_at))
        or (s.renew_after is not null and (checkout_at <= s.renew_after or consent_at <= s.renew_after))
      )
    );
$$;

-- Only the service role reaches this wrapper after the public handler has
-- validated the booking and an explicit choice with the matching version.
-- The booking and its chosen add-ons commit before consent can be usable.
-- This cannot accept or update an existing booking ID.
create function public.insert_legacy_checked_booking(p_row jsonb, p_add_ons uuid[])
returns public.bookings language plpgsql set search_path = ''
as $$
<<checked_checkout>>
declare
  booking public.bookings;
  recipient text;
  fields text;
  booked_at timestamptz;
begin
  p_row := p_row - array['id', 'created_at'];
  recipient := legacy_booking_sms.us_phone(p_row->>'customer_phone');
  if recipient is not null then
    perform legacy_booking_sms.lock_phone(recipient);
    if exists (
      select 1 from public.bookings b
      where b.deleted_at is null and b.status = 'confirmed'
        and b.booking_date = (p_row->>'booking_date')::date
        and b.start_time = (p_row->>'start_time')::time
        and legacy_booking_sms.us_phone(b.customer_phone) = checked_checkout.recipient
    ) then
      raise exception 'checked_booking_already_exists' using errcode = '23505';
    end if;
  end if;

  select pg_catalog.string_agg(pg_catalog.quote_ident(k), ', ')
  into fields from pg_catalog.jsonb_object_keys(p_row) k;
  execute pg_catalog.format(
    'insert into public.bookings (%1$s) select %1$s from pg_catalog.jsonb_populate_record(null::public.bookings, $1) returning *',
    fields
  ) using p_row into booking;

  insert into public.booking_add_ons (booking_id, add_on_id)
  select booking.id, line.id from pg_catalog.unnest(p_add_ons) as line(id);

  booked_at := clock_timestamp();
  if booking.status = 'confirmed'
    and legacy_booking_sms.phone_allows_consent(recipient, booking.created_at, booked_at) then
    insert into legacy_booking_sms.appointments (booking_id, phone, consent_version, consent_at, checkout_at, requested_start)
    values (booking.id, recipient, 'legacy-appointment-v1', booked_at, booking.created_at,
      (booking.booking_date + booking.start_time) at time zone 'America/Los_Angeles');
  end if;
  return booking;
end;
$$;

revoke all on function legacy_booking_sms.us_phone(text) from public, anon, authenticated;
revoke all on function legacy_booking_sms.lock_phone(text) from public, anon, authenticated;
revoke all on function legacy_booking_sms.phone_allows_consent(text,timestamptz,timestamptz) from public, anon, authenticated;
revoke all on function public.insert_legacy_checked_booking(jsonb,uuid[]) from public, anon, authenticated;
grant execute on function legacy_booking_sms.us_phone(text) to service_role;
grant execute on function legacy_booking_sms.lock_phone(text) to service_role;
grant execute on function legacy_booking_sms.phone_allows_consent(text,timestamptz,timestamptz) to service_role;
grant execute on function public.insert_legacy_checked_booking(jsonb,uuid[]) to service_role;
