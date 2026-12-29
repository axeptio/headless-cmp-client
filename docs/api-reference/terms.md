# Terms & Conditions

Fetches the published Terms & Conditions for a configuration, either as structured content you
render natively or as a PDF you display or let the user download. Pair it with a consent
submission to the `terms` collection to record that the user accepted them.

---

## Fetch terms content

```
GET /mobile/terms/{projectId}/{configId}
```

**Headers:** `Authorization: Bearer YOUR_API_TOKEN`

**Path parameters:**
- `projectId`: Your project identifier (24-char hex)
- `configId`: The configuration identifier

**Query parameters:**
- `tag` (optional): The published version to fetch. Defaults to `latest`.

**Example:**

```bash
curl "https://headless-api.axeptio.tech/mobile/terms/YOUR_PROJECT_ID/YOUR_CONFIG_ID?tag=latest" \
  -H "Authorization: Bearer YOUR_API_TOKEN"
```

**Response:**

```json
{
  "projectId": "6ae9b8d79ab64db51678bfad",
  "identifier": "6b3391b0e45b621043c7e705",
  "language": null,
  "tag": "0.0.1",
  "versionName": null,
  "publishedAt": "2026-12-29T10:55:44.178Z",
  "pdfUrl": "https://client.axept.io/content/6ae9b8d79ab64db51678bfad/contracts/6b3391b0e45b621043c7e705/0.0.1.pdf",
  "content": {
    "strings": {},
    "sections": [
      {
        "uid": "21f5750e-4dd5-4e46-a149-7c979f95cea4",
        "title": "1. Lorem ipsum dolor [Niveau 2]",
        "name": "1-lorem-ipsum-dolor-niveau-2",
        "blocks": [
          {
            "uid": "34f4b74d-994f-4f28-a7f0-d337bc296363",
            "type": "title",
            "content": "1. Lorem ipsum dolor <em>[Niveau 2]</em>"
          },
          {
            "uid": "ec717116-587f-4676-80ee-08552e0a8e59",
            "type": "image",
            "content": {
              "src": "https://axeptio.imgix.net/2026/12/3d082aeb-dac0-4480-af05-71019b8e7749.png",
              "hash": "47e1970cd08993dc5284bc5dfd89619596c443491c2b4f7aa170c6f41eca8e2e"
            }
          },
          {
            "uid": "ae6f2595-ade9-4763-840b-7d307fe9d579",
            "type": "richText",
            "content": "<p>Morbi vel diam nulla facilisi : </p>"
          }
        ]
      }
    ]
  }
}
```

Captured from production, then shortened: it shows the first of six sections, and three of that
section's 14 blocks. The values shown are unchanged.

**Field notes:**

| Field | Description |
|-------|-------------|
| `identifier` | The `configId` these terms belong to |
| `language` | Language of the published content. `null` when the published version carries none |
| `tag` | The published version that was served, such as `0.0.1`. A request for `latest` returns the version it resolves to |
| `versionName` | Human-readable version label from the back-office. `null` when none was entered |
| `publishedAt` | When this version was published |
| `pdfUrl` | URL of the PDF for this version. `null` when none was published |
| `content.strings` | Key/value UI labels; `{}` when none are published |
| `content.sections` | Ordered sections; `[]` when none are published |

**Section fields:**

| Field | Description |
|-------|-------------|
| `uid` | Unique section identifier |
| `title` | Section heading, as plain text |
| `name` | Slug of the section |
| `blocks` | Ordered content blocks, each `{ uid, type, content }`, some with `options` |

A section can also carry the display settings `displayInToC` and `excludeFromPdf`.

**Block types:**

| `type` | `content` |
|--------|-----------|
| `title` | String, can contain HTML |
| `richText` | HTML string. `<p></p>` is an empty paragraph |
| `image` | Object with the image URL in `src` |
| `linkToSection` | Object with the link label in `text`. `options.href` holds the `uid` of the target section |
| `spacer` | Empty object |

Render the blocks in order, and skip any `type` you do not handle. There is no `body` field: the
text of a section is in its blocks.

**Responses:** `200` content, `401` unauthorized, `404` not found, `502` upstream unavailable

A configuration with no published terms returns `404`:

```json
{
  "error": "not_found",
  "message": "No published terms for this configuration",
  "timestamp": "2025-06-01T12:00:00.000Z"
}
```

---

## Download the terms PDF

```
GET /mobile/terms/{projectId}/{configId}/pdf
```

Same parameters, including the optional `?tag=`. Returns the PDF itself
(`Content-Type: application/pdf`, served inline as `terms-<configId>-<tag>.pdf`), not JSON.

Returns `404 no PDF available for these terms` when the published version has no PDF attached, so
check for it rather than assuming the download will succeed.

---

## Recording acceptance

Terms acceptance is a consent record like any other — submit it to the `terms` collection:

```
POST /mobile/consents/{projectId}/terms/{configId}
```

`terms` is the public alias for the internal `contractsV2` collection; both route to the same
place, and `terms` is the name to use in new integrations. The same alias applies when reading the
record back:

```
GET /mobile/client/{projectId}/consents/{token}?service=terms&identifier={configId}
```

See [Consent Model: Collection types](../getting-started/consent-model.md#collection-types) for the
payload, and [API Reference](overview.md#submit-consent) for the submission contract.

---

## Related

- [API Reference](overview.md)
- [Consent Model](../getting-started/consent-model.md)
- [Identifiers](../getting-started/identifiers.md)
