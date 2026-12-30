-- The whole database of SaaS Inventory. scripts/database.mjs runs this once, before a build.
-- Needs Neon with Auth and the Data API switched on: they add neon_auth."user", auth.user_id()
-- and the role "authenticated", which every signed-in browser uses.

-- ==========================================
-- People and workspaces
-- ==========================================

-- A copy of the email, so that screens can show names next to tasks and logs
CREATE TABLE public.users (
  id uuid PRIMARY KEY,
  email text NOT NULL,
  raw_user_meta_data jsonb
);

CREATE TABLE public.organizations (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  name text NOT NULL,
  phone text,
  address text,
  location_url text,
  gst_number text,
  website text,
  billing_email text,
  subscription_tier text DEFAULT 'FREE',
  role_settings jsonb DEFAULT '{"MANAGER":["dashboard","projects","clients","suppliers","categories","products","products_import","products_in","products_out","products_logs","billing","amc","reports","tasks"],"TECHNICIAN":["dashboard","projects","products_in","products_out","tasks"]}'::jsonb,
  created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- A person belongs to one workspace
CREATE TABLE public.organization_members (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  user_id uuid UNIQUE NOT NULL,
  role text NOT NULL CHECK (role IN ('ADMIN', 'MANAGER', 'TECHNICIAN')),
  assigned_manager_id uuid REFERENCES public.users(id) ON DELETE SET NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  CONSTRAINT organization_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE
);

-- Whoever signs up with an invited email joins that workspace
CREATE TABLE public.team_invites (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  email text NOT NULL CHECK (email = lower(email)),
  role text NOT NULL CHECK (role IN ('MANAGER', 'TECHNICIAN')),
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  UNIQUE (organization_id, email)
);

-- Who is asking, where they work, and as what. Disabled members get nothing.
CREATE FUNCTION public.my_id() RETURNS uuid
LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT nullif(auth.user_id(), '')::uuid
$$;

CREATE FUNCTION public.my_org() RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT organization_id FROM public.organization_members WHERE user_id = public.my_id() AND is_active
$$;

CREATE FUNCTION public.my_role() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT role FROM public.organization_members WHERE user_id = public.my_id() AND is_active
$$;

-- Called after every sign in. Joins the invited workspace, and returns the workspace or null.
CREATE FUNCTION public.open_workspace() RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  account record;
  invite record;
  org uuid;
BEGIN
  SELECT id, lower(email) AS email, "emailVerified" AS verified INTO account FROM neon_auth."user" WHERE id = public.my_id();
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sign in first.';
  END IF;

  INSERT INTO public.users (id, email) VALUES (account.id, account.email)
  ON CONFLICT (id) DO UPDATE SET email = excluded.email;

  SELECT organization_id INTO org FROM public.organization_members WHERE user_id = account.id;
  -- Only a confirmed email may use an invite, otherwise anyone could type someone else's
  IF org IS NULL AND account.verified THEN
    SELECT * INTO invite FROM public.team_invites WHERE email = account.email ORDER BY created_at LIMIT 1;
    IF FOUND THEN
      INSERT INTO public.organization_members (organization_id, user_id, role) VALUES (invite.organization_id, account.id, invite.role);
      DELETE FROM public.team_invites WHERE email = account.email;
      org := invite.organization_id;
    END IF;
  END IF;
  RETURN org;
END;
$$;

CREATE FUNCTION public.create_workspace(
  p_name text, p_phone text, p_address text DEFAULT NULL, p_location_url text DEFAULT NULL,
  p_gst_number text DEFAULT NULL, p_website text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  org uuid;
  mail text;
BEGIN
  IF public.open_workspace() IS NOT NULL THEN
    RAISE EXCEPTION 'You already belong to a workspace.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM neon_auth."user" WHERE id = public.my_id() AND "emailVerified") THEN
    RAISE EXCEPTION 'Confirm your email first.';
  END IF;
  IF coalesce(trim(p_name), '') = '' THEN
    RAISE EXCEPTION 'Enter the company name.';
  END IF;
  SELECT email INTO mail FROM public.users WHERE id = public.my_id();

  INSERT INTO public.organizations (name, phone, address, location_url, gst_number, website, billing_email)
  VALUES (trim(p_name), p_phone, p_address, p_location_url, p_gst_number, p_website, mail)
  RETURNING id INTO org;
  INSERT INTO public.organization_members (organization_id, user_id, role) VALUES (org, public.my_id(), 'ADMIN');
  RETURN org;
END;
$$;

CREATE FUNCTION public.invite_member(p_email text, p_role text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  mail text := lower(trim(p_email));
BEGIN
  IF ((public.my_role() = 'ADMIN' AND p_role IN ('MANAGER', 'TECHNICIAN'))
      OR (public.my_role() = 'MANAGER' AND p_role = 'TECHNICIAN')) IS NOT TRUE THEN
    RAISE EXCEPTION 'You cannot add someone with this role.';
  END IF;
  IF mail !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$' THEN
    RAISE EXCEPTION 'Enter a valid email address.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.organization_members m JOIN public.users u ON u.id = m.user_id
             WHERE u.email = mail AND m.organization_id = public.my_org()) THEN
    RAISE EXCEPTION 'This person is already in your team.';
  END IF;
  INSERT INTO public.team_invites (organization_id, email, role) VALUES (public.my_org(), mail, p_role)
  ON CONFLICT (organization_id, email) DO UPDATE SET role = excluded.role;
END;
$$;

-- An admin cannot change their own role or switch themselves off, so a workspace always keeps one
CREATE POLICY "See yourself and your team" ON public.organization_members FOR SELECT TO authenticated
  USING (user_id = (SELECT public.my_id()) OR organization_id = (SELECT public.my_org()));
CREATE POLICY "Admins change others" ON public.organization_members FOR UPDATE TO authenticated
  USING ((SELECT public.my_role()) = 'ADMIN' AND organization_id = (SELECT public.my_org()) AND user_id <> (SELECT public.my_id()))
  WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE POLICY "See your workspace" ON public.organizations FOR SELECT TO authenticated
  USING (id = (SELECT public.my_org()));
CREATE POLICY "Admins change the workspace" ON public.organizations FOR UPDATE TO authenticated
  USING (id = (SELECT public.my_org()) AND (SELECT public.my_role()) = 'ADMIN')
  WITH CHECK (id = (SELECT public.my_org()));

CREATE POLICY "See your team's emails" ON public.users FOR SELECT TO authenticated
  USING (id = (SELECT public.my_id()) OR id IN (SELECT user_id FROM public.organization_members WHERE organization_id = (SELECT public.my_org())));

CREATE POLICY "See invites" ON public.team_invites FOR SELECT TO authenticated
  USING (organization_id = (SELECT public.my_org()) AND (SELECT public.my_role()) IN ('ADMIN', 'MANAGER'));
CREATE POLICY "Take back invites" ON public.team_invites FOR DELETE TO authenticated
  USING (organization_id = (SELECT public.my_org()) AND (SELECT public.my_role()) = 'ADMIN');

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organization_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.team_invites ENABLE ROW LEVEL SECURITY;

-- ==========================================
-- Work: everyone in a workspace shares these
-- ==========================================

CREATE TABLE public.clients (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  name text NOT NULL,
  company_name text,
  email text,
  phone text NOT NULL,
  address text,
  gst_number text,
  location_url text,
  notes text
);

ALTER TABLE public.clients ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.clients FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.suppliers (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  company_name text NOT NULL,
  contact_person text,
  email text,
  phone text NOT NULL,
  address text,
  gst_number text,
  categories text,
  payment_terms text,
  notes text
);

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.suppliers FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.categories (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  name text NOT NULL,
  description text,
  UNIQUE (organization_id, name)
);

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.categories FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.products (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  sku text NOT NULL,
  name text NOT NULL,
  brand text,
  category_id uuid REFERENCES public.categories(id) ON DELETE SET NULL,
  supplier_id uuid REFERENCES public.suppliers(id) ON DELETE SET NULL,
  description text,
  base_price numeric(10,2) DEFAULT 0.00,
  selling_price numeric(10,2) DEFAULT 0.00,
  tax_rate numeric(5,2) DEFAULT 18.00,
  unit text DEFAULT 'Pieces',
  min_stock_alert integer DEFAULT 5,
  current_stock integer DEFAULT 0,
  UNIQUE (organization_id, sku)
);

ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.products FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.stock_transactions (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  product_id uuid REFERENCES public.products(id) ON DELETE CASCADE NOT NULL,
  transaction_type text NOT NULL CHECK (transaction_type IN ('IN', 'OUT', 'ADJUST')),
  quantity integer NOT NULL,
  reference_no text,
  unit_cost numeric(10,2),
  notes text,
  user_email text
);

ALTER TABLE public.stock_transactions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.stock_transactions FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.projects (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  title text NOT NULL,
  project_code text,
  client_id uuid REFERENCES public.clients(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'LEAD' CHECK (status IN ('LEAD','SURVEY','QUOTED','WON','INSTALLING','COMPLETED','LOST')),
  project_manager text,
  start_date date,
  end_date date,
  contract_value numeric(12,2),
  site_address text,
  scope_notes text,
  UNIQUE (organization_id, project_code)
);

ALTER TABLE public.projects ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.projects FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.project_bom (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE CASCADE NOT NULL,
  product_id uuid REFERENCES public.products(id) ON DELETE RESTRICT NOT NULL,
  quantity integer NOT NULL DEFAULT 1,
  unit_sell_price numeric(10,2) NOT NULL,
  notes text
);

ALTER TABLE public.project_bom ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.project_bom FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.quotations (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  quote_number text NOT NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE CASCADE,
  client_id uuid REFERENCES public.clients(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','SENT','ACCEPTED','REJECTED','EXPIRED','CANCELLED')),
  valid_until date,
  line_items jsonb DEFAULT '[]'::jsonb,
  bom_sell_value numeric(12,2) DEFAULT 0,
  cabling_cost numeric(12,2) DEFAULT 0,
  labor_cost numeric(12,2) DEFAULT 0,
  other_cost numeric(12,2) DEFAULT 0,
  discount_pct numeric(5,2) DEFAULT 0,
  discount_amt numeric(12,2) DEFAULT 0,
  subtotal_after_discount numeric(12,2) DEFAULT 0,
  gst_rate numeric(5,2) DEFAULT 18,
  gst_amt numeric(12,2) DEFAULT 0,
  grand_total numeric(12,2) DEFAULT 0,
  terms_and_conditions text,
  notes text,
  UNIQUE (organization_id, quote_number)
);

ALTER TABLE public.quotations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.quotations FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.amc_contracts (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  contract_number text NOT NULL,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  client_id uuid REFERENCES public.clients(id) ON DELETE CASCADE NOT NULL,
  status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','EXPIRED','CANCELLED','PENDING')),
  start_date date NOT NULL,
  end_date date NOT NULL,
  annual_value numeric(12,2) DEFAULT 0,
  coverage_details text,
  visit_frequency text DEFAULT 'Quarterly',
  notes text,
  UNIQUE (organization_id, contract_number)
);

ALTER TABLE public.amc_contracts ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.amc_contracts FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.invoices (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  invoice_number text NOT NULL,
  client_id uuid REFERENCES public.clients(id) ON DELETE CASCADE NOT NULL,
  reference_type text NOT NULL CHECK (reference_type IN ('PROJECT', 'TASK', 'AMC', 'GENERAL')),
  reference_id uuid,
  status text NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','SENT','PARTIAL','PAID','OVERDUE')),
  due_date date,
  subtotal numeric(12,2) DEFAULT 0,
  tax_amt numeric(12,2) DEFAULT 0,
  discount_amt numeric(12,2) DEFAULT 0,
  grand_total numeric(12,2) DEFAULT 0,
  notes text,
  UNIQUE (organization_id, invoice_number)
);

ALTER TABLE public.invoices ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.invoices FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.invoice_line_items (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  invoice_id uuid REFERENCES public.invoices(id) ON DELETE CASCADE NOT NULL,
  description text NOT NULL,
  quantity numeric(10,2) DEFAULT 1,
  unit_price numeric(12,2) DEFAULT 0,
  total_price numeric(12,2) DEFAULT 0
);

ALTER TABLE public.invoice_line_items ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.invoice_line_items FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.expenses (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  expense_number text NOT NULL,
  category text NOT NULL CHECK (category IN ('PARTS', 'LABOR', 'TRAVEL', 'OFFICE', 'SOFTWARE', 'OTHER')),
  reference_type text DEFAULT 'GENERAL' CHECK (reference_type IN ('PROJECT', 'TASK', 'GENERAL')),
  reference_id uuid,
  amount numeric(12,2) NOT NULL,
  vendor_name text,
  incurred_date date NOT NULL DEFAULT CURRENT_DATE,
  status text NOT NULL DEFAULT 'UNPAID' CHECK (status IN ('UNPAID', 'PAID')),
  notes text,
  UNIQUE (organization_id, expense_number)
);

ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.expenses FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.payment_receipts (
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  receipt_number text NOT NULL,
  invoice_id uuid REFERENCES public.invoices(id) ON DELETE CASCADE NOT NULL,
  amount numeric(12,2) NOT NULL,
  payment_date date NOT NULL DEFAULT CURRENT_DATE,
  payment_mode text NOT NULL DEFAULT 'Bank Transfer' CHECK (payment_mode IN ('Cash','Cheque','Bank Transfer','UPI','NEFT','RTGS')),
  reference_no text,
  notes text,
  UNIQUE (organization_id, receipt_number)
);

ALTER TABLE public.payment_receipts ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.payment_receipts FOR ALL TO authenticated USING (organization_id = (SELECT public.my_org())) WITH CHECK (organization_id = (SELECT public.my_org()));

CREATE TABLE public.tasks (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  created_at timestamp with time zone DEFAULT now() NOT NULL,
  title text NOT NULL,
  description text,
  assigned_to uuid REFERENCES public.users(id) ON DELETE SET NULL,
  created_by uuid REFERENCES public.users(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'IN_PROGRESS', 'COMPLETED', 'BLOCKED')),
  priority text NOT NULL DEFAULT 'MEDIUM' CHECK (priority IN ('LOW', 'MEDIUM', 'HIGH')),
  due_date date,
  project_id uuid REFERENCES public.projects(id) ON DELETE SET NULL,
  amc_id uuid REFERENCES public.amc_contracts(id) ON DELETE SET NULL,
  billable boolean DEFAULT false,
  billing_amount numeric(12,2) DEFAULT 0,
  comments jsonb DEFAULT '[]'::jsonb
);

ALTER TABLE public.tasks ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Share inside the workspace" ON public.tasks 
  FOR ALL TO authenticated 
  USING (organization_id = (SELECT public.my_org())) 
  WITH CHECK (organization_id = (SELECT public.my_org()));

-- Fills in the workspace, so the screens do not have to send it
CREATE FUNCTION public.inject_organization_id() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  NEW.organization_id := coalesce(NEW.organization_id, public.my_org());
  IF NEW.organization_id IS NULL THEN
    RAISE EXCEPTION 'You do not belong to a workspace.';
  END IF;
  RETURN NEW;
END;
$$;

DO $$
DECLARE
  tbl text;
BEGIN
  FOREACH tbl IN ARRAY ARRAY['clients', 'suppliers', 'categories', 'products', 'stock_transactions', 'projects', 'project_bom',
    'quotations', 'amc_contracts', 'invoices', 'invoice_line_items', 'expenses', 'payment_receipts', 'tasks']
  LOOP
    EXECUTE format('CREATE TRIGGER trg_inject_org_id BEFORE INSERT ON public.%I FOR EACH ROW EXECUTE FUNCTION public.inject_organization_id()', tbl);
  END LOOP;
END $$;

-- ==========================================
-- AMC Automated Task Generation Triggers
-- ==========================================
CREATE FUNCTION public.create_amc_task_on_insert()
RETURNS TRIGGER AS $$
DECLARE
  client_name text;
BEGIN
  -- Fetch the client name locally for the title
  SELECT name INTO client_name FROM public.clients WHERE id = NEW.client_id LIMIT 1;

  -- Generate the pending tracking task corresponding to the AMC expiration date
  INSERT INTO public.tasks (
    organization_id, 
    title, 
    description, 
    status, 
    priority, 
    due_date
  )
  VALUES (
    NEW.organization_id,
    'AMC Contract Expiration: ' || COALESCE(client_name, 'Unknown Client'),
    'Automated System Alert: AMC Contract #' || NEW.contract_number || ' expires on ' || NEW.end_date || '. Please reach out to the client for renewal processing.',
    'PENDING',
    'HIGH',
    NEW.end_date
  );

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- Drop trigger if exists to prevent duplicates on multiple runs

-- Attach trigger natively to amc_contracts insertions
CREATE TRIGGER amc_creation_task_trigger
AFTER INSERT ON public.amc_contracts
FOR EACH ROW
EXECUTE FUNCTION public.create_amc_task_on_insert();

CREATE FUNCTION public.create_amc_invoice_on_insert()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO public.invoices (
    organization_id, 
    invoice_number, 
    client_id, 
    reference_type, 
    reference_id, 
    status, 
    grand_total,
    due_date
  )
  VALUES (
    NEW.organization_id,
    'INV-' || NEW.contract_number,
    NEW.client_id,
    'AMC',
    NEW.id,
    'DRAFT',
    NEW.annual_value,
    NEW.start_date
  )
  ON CONFLICT (organization_id, invoice_number) DO NOTHING;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

CREATE TRIGGER amc_creation_invoice_trigger
AFTER INSERT ON public.amc_contracts
FOR EACH ROW
EXECUTE FUNCTION public.create_amc_invoice_on_insert();

-- ==========================================
-- Audit Log Trail System
-- ==========================================
CREATE TABLE public.audit_logs (
  id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  organization_id uuid REFERENCES public.organizations(id) ON DELETE CASCADE NOT NULL,
  action_type text NOT NULL,
  table_name text NOT NULL,
  record_id text NOT NULL,
  user_id uuid REFERENCES public.users(id) ON DELETE SET NULL,
  old_data jsonb,
  new_data jsonb,
  timestamp timestamp with time zone DEFAULT now() NOT NULL
);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can view audit logs of their organization" ON public.audit_logs FOR SELECT TO authenticated USING (organization_id = (SELECT public.my_org()));

CREATE FUNCTION public.record_audit()
RETURNS trigger AS $$
DECLARE
  org_id uuid;
  user_id uuid;
BEGIN
  user_id := public.my_id();
  IF TG_OP = 'INSERT' THEN
    org_id := NEW.organization_id;
    INSERT INTO public.audit_logs (organization_id, action_type, table_name, record_id, user_id, new_data)
    VALUES (org_id, TG_OP, TG_TABLE_NAME, NEW.id::text, user_id, row_to_json(NEW)::jsonb);
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    org_id := NEW.organization_id;
    INSERT INTO public.audit_logs (organization_id, action_type, table_name, record_id, user_id, old_data, new_data)
    VALUES (org_id, TG_OP, TG_TABLE_NAME, NEW.id::text, user_id, row_to_json(OLD)::jsonb, row_to_json(NEW)::jsonb);
    RETURN NEW;
  ELSIF TG_OP = 'DELETE' THEN
    org_id := OLD.organization_id;
    INSERT INTO public.audit_logs (organization_id, action_type, table_name, record_id, user_id, old_data)
    VALUES (org_id, TG_OP, TG_TABLE_NAME, OLD.id::text, user_id, row_to_json(OLD)::jsonb);
    RETURN OLD;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = '';

-- Attach Audit Triggers to major tables
CREATE TRIGGER trg_audit_quotations_ins AFTER INSERT ON public.quotations FOR EACH ROW EXECUTE FUNCTION public.record_audit();
CREATE TRIGGER trg_audit_quotations_upd AFTER UPDATE ON public.quotations FOR EACH ROW EXECUTE FUNCTION public.record_audit();
CREATE TRIGGER trg_audit_quotations_del AFTER DELETE ON public.quotations FOR EACH ROW EXECUTE FUNCTION public.record_audit();

CREATE TRIGGER trg_audit_invoices_ins AFTER INSERT ON public.invoices FOR EACH ROW EXECUTE FUNCTION public.record_audit();
CREATE TRIGGER trg_audit_invoices_upd AFTER UPDATE ON public.invoices FOR EACH ROW EXECUTE FUNCTION public.record_audit();
CREATE TRIGGER trg_audit_invoices_del AFTER DELETE ON public.invoices FOR EACH ROW EXECUTE FUNCTION public.record_audit();

-- ==========================================
-- What a signed-in browser may use. The rules above decide which rows.
-- ==========================================
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC, authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, authenticated;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON
  public.clients, public.suppliers, public.categories, public.products, public.stock_transactions, public.projects,
  public.project_bom, public.quotations, public.amc_contracts, public.invoices, public.invoice_line_items,
  public.expenses, public.payment_receipts, public.tasks TO authenticated;
GRANT SELECT ON public.users, public.organizations, public.organization_members, public.audit_logs TO authenticated;
GRANT UPDATE (name, phone, address, location_url, gst_number, website, billing_email, role_settings) ON public.organizations TO authenticated;
GRANT UPDATE (role, is_active, assigned_manager_id, created_at) ON public.organization_members TO authenticated;
GRANT SELECT, DELETE ON public.team_invites TO authenticated;
GRANT EXECUTE ON FUNCTION public.my_id(), public.my_org(), public.my_role(), public.open_workspace(),
  public.create_workspace(text, text, text, text, text, text), public.invite_member(text, text) TO authenticated;

-- Tells the Data API about the new tables
NOTIFY pgrst, 'reload schema';
