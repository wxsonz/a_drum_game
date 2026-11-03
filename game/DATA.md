# DATA.md: data tables (DATA-2)

> One section per file in `data/`. Updated in the same change as the file.

## data/<table>.csv
- Loaded into: `data.<table>`
- Rows refer to: `<other table>`, by name
- Named rows the code uses (DATA-7): `data.row_<name>`

| Column | Type | Unit | Range | Meaning |
|---|---|---|---|---|
| name | string | - | unique | the name other tables use |
