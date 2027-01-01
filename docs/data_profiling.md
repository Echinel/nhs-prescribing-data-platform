# Data profiling report: EPD with SNOMED code, September 2026

Source: NHSBSA Open Data Portal (revised file). Licence: Open Government Licence 3.0.

## 1. Results

| Check | Result |
| --- | --- |
| Rows / columns | 18,386,869 / 27 |
| Reporting months in file | 2026-09 only |
| Empty ADDRESS_1 and POSTCODE | 11,469 each |
| Empty ADDRESS_2 / 3 / 4 | 1,207,464 / 590,929 / 2,672,836 |
| Empty SNOMED_CODE | 11,094 |
| Non-numeric or negative values (QUANTITY, ITEMS, TOTAL_QUANTITY, NIC, ACTUAL_COST) | 0 |
| TOTAL_QUANTITY different from QUANTITY x ITEMS | 0 |

## 2. Control totals

| Measure | Total |
| --- | --- |
| ITEMS | 110,516,542 |
| TOTAL_QUANTITY | 8,772,457,805.46 |
| NIC | 1,038,346,745.30 |
| ACTUAL_COST | 997,667,357.55 (rounded) |

## 3. Grain

| Key tested | Repeated keys |
| --- | --- |
| Month, practice, BNF presentation, SNOMED | 3,953,188 |
| Month, practice, BNF presentation, SNOMED, quantity | 2 |

Both remaining cases are unidentified prescribing (PRACTICE_CODE `-`). Each has two rows with the same descriptive values and different measures, so they are not exact duplicates. The published columns do not explain why they are separate.

**Decision:** the fact grain is month, practice, BNF presentation, SNOMED code and quantity. Staging keeps every source row. The fact table sums the measures for rows that share the key, giving 18,386,867 rows with unchanged totals.

## 4. Rules for the next layers

- Keep all codes as text.
- Replace an empty SNOMED_CODE with `Unknown`.
- Map PRACTICE_CODE `-` to an Unknown practice and keep the rows. A `-` is a placeholder, so empty-value checks do not catch it.
- Remove no row only because its key repeats. Quarantine exact duplicate rows for investigation.
- Reconcile the four control totals between every layer.

## 5. Changes needed to the BRD

- DQ04: quarantine exact duplicates; combine rows that share the key but have different measures.
- FR07 and DQ08: account for combined rows when reconciling row counts.

## 6. Data dictionary

| Column | Staging type | Meaning |
| --- | --- | --- |
| YEAR_MONTH | text | Prescribing month (YYYY-MM) |
| REGIONAL_OFFICE_NAME, REGIONAL_OFFICE_CODE | text | NHS England region |
| ICB_NAME, ICB_CODE | text | Integrated Care Board |
| PCO_NAME, PCO_CODE | text | Primary care organisation |
| PRACTICE_NAME, PRACTICE_CODE | text | Practice or prescribing organisation |
| ADDRESS_1 to ADDRESS_4, POSTCODE | text | Practice address |
| BNF_CHEMICAL_SUBSTANCE_CODE, BNF_CHEMICAL_SUBSTANCE | text | Chemical substance |
| BNF_PRESENTATION_CODE, BNF_PRESENTATION_NAME | text | Specific medicine or product form |
| BNF_CHAPTER_PLUS_CODE | text | BNF chapter number and name |
| QUANTITY | decimal | Quantity per item |
| ITEMS | integer | Number of prescription items |
| TOTAL_QUANTITY | decimal | QUANTITY x ITEMS |
| ADQ_USAGE | decimal | Usage based on average daily quantity |
| NIC | decimal | Net Ingredient Cost (GBP) |
| ACTUAL_COST | decimal | Actual cost (GBP) |
| UNIDENTIFIED | text | Y marks unidentified prescribing |
| SNOMED_CODE | text | SNOMED CT product code |
