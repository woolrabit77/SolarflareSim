//! Lossless, engine-neutral JSON. Only this boundary interprets scalar tags.
use serde::{de::DeserializeOwned, Serialize};
use serde_json::Value as Json;
use serde_value::Value as V;
use sim_core::DataError;
use std::collections::BTreeMap;

fn unpack(j: &Json, path: &str) -> Result<V, DataError> {
    let bad = |why: &str| DataError::new(path, why);
    Ok(match j {
        Json::Null => V::Unit,
        Json::Bool(b) => V::Bool(*b),
        Json::String(s) if s.starts_with("f:") => {
            let hex = &s[2..];
            if hex.len() != 16 || !hex.is_ascii() {
                return Err(bad("expected eight little-endian hex bytes"));
            }
            let mut bytes = [0; 8];
            for (i, byte) in bytes.iter_mut().enumerate() {
                *byte = u8::from_str_radix(&hex[i * 2..i * 2 + 2], 16)
                    .map_err(|_| bad("invalid f64 hex"))?;
            }
            V::F64(f64::from_le_bytes(bytes))
        }
        Json::String(s) if s.starts_with("i:") => {
            let n = s[2..]
                .parse::<i64>()
                .map_err(|_| bad("outside signed 64-bit integer range"))?;
            if n < 0 {
                V::I64(n)
            } else {
                V::U64(n as u64)
            }
        }
        Json::String(s) => V::String(s.strip_prefix("s:").unwrap_or(s).to_owned()),
        Json::Array(a) => V::Seq(
            a.iter()
                .enumerate()
                .map(|(i, x)| unpack(x, &format!("{path}[{i}]")))
                .collect::<Result<_, _>>()?,
        ),
        Json::Object(m) => V::Map(
            m.iter()
                .map(|(k, x)| Ok((V::String(k.clone()), unpack(x, &format!("{path}.{k}"))?)))
                .collect::<Result<BTreeMap<_, _>, DataError>>()?,
        ),
        Json::Number(_) => return Err(bad("untagged number in exact data")),
    })
}
fn pack(v: V) -> Result<Json, DataError> {
    let integer = |n: i128| -> Result<Json, DataError> {
        i64::try_from(n)
            .map(|v| Json::String(format!("i:{v}")))
            .map_err(|_| DataError::new("integer", "exceeds signed 64-bit legacy range"))
    };
    Ok(match v {
        V::Bool(b) => Json::Bool(b),
        V::String(s) => Json::String(if ["f:", "i:", "s:"].iter().any(|p| s.starts_with(p)) {
            format!("s:{s}")
        } else {
            s
        }),
        V::F64(x) => Json::String(format!("f:{:016x}", u64::from_be_bytes(x.to_le_bytes()))),
        V::I8(n) => return integer(n.into()),
        V::I16(n) => return integer(n.into()),
        V::I32(n) => return integer(n.into()),
        V::I64(n) => return integer(n.into()),
        V::U8(n) => return integer(n.into()),
        V::U16(n) => return integer(n.into()),
        V::U32(n) => return integer(n.into()),
        V::U64(n) => return integer(n.into()),
        V::Unit | V::Option(None) => Json::Null,
        V::Option(Some(x)) | V::Newtype(x) => return pack(*x),
        V::Seq(a) => Json::Array(a.into_iter().map(pack).collect::<Result<_, _>>()?),
        V::Map(m) => Json::Object(
            m.into_iter()
                .map(|(k, v)| match k {
                    V::String(k) => Ok((k, pack(v)?)),
                    _ => Err(DataError::new("key", "object keys must be strings")),
                })
                .collect::<Result<_, _>>()?,
        ),
        _ => return Err(DataError::new("value", "unsupported scalar type")),
    })
}
pub(crate) fn decode<T: DeserializeOwned>(j: &Json, path: &str) -> Result<T, DataError> {
    unpack(j, path)?
        .deserialize_into()
        .map_err(|e| DataError::new(path, e.to_string()))
}
pub(crate) fn encode<T: Serialize>(x: &T) -> Result<Json, DataError> {
    pack(serde_value::to_value(x).map_err(|e| DataError::new("encode", e.to_string()))?)
}
