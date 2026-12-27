# mimic

MIME types for Rattle programs, such as `text/html; charset=utf-8`: reading them as they come in a `Content-Type` header,
changing them and writing them, by the WHATWG MIME Sniffing Standard.

```rattle
use mimic::{MimeError, MimeType};

enum Body { Json, Form, Unsupported }

/// How a server reads a request's body.
fn body_kind(content_type: &[u8]) -> Body {
    match MimeType::parse(content_type) {
        Ok(it) if it.is_json() => Body::Json,
        Ok(it) if it.essence() == "application/x-www-form-urlencoded" => Body::Form,
        _ => Body::Unsupported,
    }
}

/// The same type with its charset set to UTF-8: `text/html;charset=utf-8`.
fn in_utf8(content_type: &[u8]) -> Result<Vec<u8>, MimeError> {
    let mut it = MimeType::parse(content_type)?;
    it.set_parameter("charset", b"utf-8")?;
    Ok(it.to_bytes())
}
```

## Interface

```rattle
pub const MAX_PARAMETERS: usize = 1000;

#[derive(Clone, Debug, PartialEq, Eq, Drop)]
pub struct MimeType { /* private */ }

impl MimeType {
    pub fn new(kind: &str, subtype: &str) -> Result<MimeType, MimeError>;
    pub fn parse(value: &[u8]) -> Result<MimeType, MimeError>;

    pub fn kind(&self) -> &str;                              // "text"
    pub fn subtype(&self) -> &str;                           // "html"
    pub fn essence(&self) -> &str;                           // "text/html"
    pub fn parameter(&self, name: &str) -> Option<&[u8]>;
    pub fn parameters(&self) -> Parameters<'_>;              // an Iterator of (&str, &[u8])
    pub fn set_parameter(&mut self, name: &str, value: &[u8]) -> Result<(), MimeError>;
    pub fn remove_parameter(&mut self, name: &str);

    pub fn is_json(&self) -> bool;
    pub fn is_xml(&self) -> bool;
    pub fn is_html(&self) -> bool;
    pub fn is_javascript(&self) -> bool;

    pub fn to_bytes(&self) -> Vec<u8>;
}

pub fn is_token(byte: u8) -> bool;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MimeError {                                         // Display and std::error::Error
    InvalidType,
    InvalidSubtype,
    InvalidParameterName,
    InvalidParameterValue,
    TooManyParameters,
}
```

## What each does

**Reading.** `parse` takes a header's value, with whitespace around it or without. It is as lenient as the standard: only a
wrong type or subtype is an error. A parameter is skipped if its name is no token, if its value has a byte that is not
allowed or is empty without quotes, or if its name came before.

**The parts.** The type, the subtype and the parameters' names are in lowercase, whatever they were read or made from. The
functions that take a parameter's name take it in any ASCII case. A parameter's value is bytes, without the quotes and escapes that
it had: HTTP allows bytes above 0x7F there and does not say what they mean.

**Changing.** `new` makes a type without parameters. `set_parameter` replaces a value where it stands, or adds the parameter
at the end. If it fails, nothing has changed.

**Writing.** `to_bytes` writes no whitespace, and puts a value in quotes only if it needs them. Two types are equal if they have
the same essence and the same parameters in the same order.

**Groups**, by the essence:

| | True of |
|---|---|
| `is_json` | `application/json`, `text/json`, and a subtype that ends in `+json` |
| `is_xml` | `application/xml`, `text/xml`, and a subtype that ends in `+xml` |
| `is_html` | `text/html` |
| `is_javascript` | `text/javascript`, and 15 older names of it |

`is_token` says whether a byte may stand in an HTTP token, which a type, a header's name and a method are made of.

| `MimeError` | When | From |
|---|---|---|
| `InvalidType` | The type is empty, or has a byte that no token has | `parse`, `new` |
| `InvalidSubtype` | The same of the subtype, or there is no `/` | `parse`, `new` |
| `InvalidParameterName` | The name is empty, or has a byte that no token has | `set_parameter` |
| `InvalidParameterValue` | The value has a control character other than the tab | `set_parameter` |
| `TooManyParameters` | The parameter is new, and there are `MAX_PARAMETERS` already | `set_parameter` |

## Limits

| | |
|---|---|
| Parameters | 1,000 (`MAX_PARAMETERS`). `parse` keeps the first 1,000 and skips the rest, and `set_parameter` gives `TooManyParameters` for one more. The value of one that is there can always be replaced |
| Memory | A copy of the parts, and 48 bytes for each parameter. A buffer that grows may have twice the room it needs |
| Time of `parse` | Linear in the length. Each parameter's name is also compared with those kept before it, 1,000 at most |

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

| | Claim |
|---|---|
| `to_bytes` and `parse` | **Correct together**: `parse` reads what `to_bytes` wrote back as the same essence and the same parameters, for every `MimeType`, changed ones included |
| `parse` | **Correct by a model**: for every input, its result, or its error, is what `parsed` in `specs/Mime.antt` gives |
| Every `MimeType` | Its type, subtype and names are tokens in lowercase, its values have only allowed bytes, no two names are the same, and there are 1,000 parameters at most |
| Every function and method but `fmt` | **Total**: it ends and never panics, for every input. That does not cover running out of memory or stack |
| Every index, slice and sum in them | **In bounds** |
| `parameters` | A `for` loop over them **ends**, which a total crate of yours needs to know |
| Every function and method | Does nothing beside giving its result but **allocate** (`specs/Allows.antt`): no file, clock or device. A crate that proves such a limit of itself can call them |

The model is mimic's own, written to be compared with the standard's text. No proof says that it is what the standard means.
`lemmas/Mime.antt` has the lemma that what is written reads back. A proof of your own takes it with
`from Rattle.mimic.specs.Lemmas.Mime use parsed-written`.

**Only tested:** that the model agrees with the standard, the groups, and what `new`, `parameter`, `parameters`, `set_parameter` and
`remove_parameter` give. The tests are:

- [web-platform-tests](https://github.com/web-platform-tests/wpt), in the repository's `conformance/`: 958 MIME types read and
  written, and 146 put in their groups. Each that is read is also written and read again, and is equal.
- In `src/tests.rt`, each error, the limit, and each reason to skip a parameter.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the
toolchain's proof report states. A program built with proofs off has only the tests.

## Standard

The [MIME Sniffing Standard](https://mimesniff.spec.whatwg.org/), sections 4.1 to 4.6. It differs in one thing: the standard has no limit
on the number of parameters.

The standard reads text, and mimic reads bytes, each as the character of its number. If your text can have characters above U+00FF,
give 0x7F for each of them: the standard refuses both in the same places.

## What it does not do

- It does not guess a type from a file's contents or its name.
- It has no strict mode: `parse` does not say which parameters it skipped.
- It takes one MIME type. A header with several, or an `Accept` header, is for the caller to take apart.
- It does not read RFC 2231's split and encoded parameters, which belong to mail and to `Content-Disposition`.
- It has four of the standard's groups, not those for images, audio and video, fonts, archives and scriptable types.
- How long a value may be is for the caller to decide before it calls.

## Licence

Apache-2.0. `NOTICE` has the terms of the standard, whose algorithms mimic follows. The repository's `conformance/` holds files of
web-platform-tests, under the BSD 3-Clause licence that is beside them. They are no part of this can.
