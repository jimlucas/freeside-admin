# Roadmap

Target Freeside 3.93; parallel read-only interface initially. 0.2.3: profile navigation, documentation and initial native customer search. Next: advanced search, customer details, packages/services, financial history, dashboard. Then secure writes, provisioning, billing, reporting, administration and parity testing. No schema changes planned.

## Search design decision
Retain global quick search for common identifiers, names, phone and email. Provide a separate Advanced Customer Search with explicit billing/service address filters. Street address is not required in quick search. Pagination remains unverified; legacy quick-search equivalence passed.

## v0.2.4 — Advanced Customer Search (approved direction)
Add a dedicated entry under Customers, explicit identity/contact filters, billing/service address selection, account status and permitted agent filters, matching options and paginated results. Combine criteria with AND semantics; preserve native rights and agent scope. Read-only. Validate against legacy advanced search and document both administrator and employee workflows.

## Customer workspace sequence
0.2.6 overview, contacts, locations, notes and combined packages/services; 0.2.7 note whitespace correction; 0.2.8 package service capacity; 0.2.9 package layout and display filtering; 0.2.10 native package display preferences and addresses; 0.2.11 grouped location header refinement; 0.2.12 service-only package locations; 0.2.13 package dates, controls and history; 0.2.14 compact history modal and audit attribution; next financial history and dashboard; 0.3.0 integrated read-only acceptance.

### 0.2.6 acceptance update
28 pass, 2 N/A, 1 package/service design correction. Packages and Services are a single hierarchical customer tab; 0.2.7 expands this combined view. Rich note formatting and combined view require retest before acceptance.
