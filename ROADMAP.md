# Roadmap

Target Freeside 3.93; parallel read-only interface initially. 0.2.3: profile navigation, documentation and initial native customer search. Next: advanced search, customer details, packages/services, financial history, dashboard. Then secure writes, provisioning, billing, reporting, administration and parity testing. No schema changes planned.

## Search design decision
Retain global quick search for common identifiers, names, phone and email. Provide a separate Advanced Customer Search with explicit billing/service address filters. Street address is not required in quick search. Pagination remains unverified; legacy quick-search equivalence passed.

## v0.2.4 — Advanced Customer Search (approved direction)
Add a dedicated entry under Customers, explicit identity/contact filters, billing/service address selection, account status and permitted agent filters, matching options and paginated results. Combine criteria with AND semantics; preserve native rights and agent scope. Read-only. Validate against legacy advanced search and document both administrator and employee workflows.
