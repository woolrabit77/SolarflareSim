//! Legacy JSON sometimes stores integer columns as integral floating-point values.
use serde::de::{self, Visitor};
use std::fmt;
pub(crate) fn signed<'de, D: serde::Deserializer<'de>>(d: D) -> Result<i64, D::Error> {
    struct Integral;
    impl<'de> Visitor<'de> for Integral {
        type Value = i64;
        fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result {
            write!(f, "an exact signed integer")
        }
        fn visit_i64<E: de::Error>(self, v: i64) -> Result<i64, E> {
            Ok(v)
        }
        fn visit_u64<E: de::Error>(self, v: u64) -> Result<i64, E> {
            i64::try_from(v).map_err(E::custom)
        }
        fn visit_f64<E: de::Error>(self, v: f64) -> Result<i64, E> {
            if !v.is_finite() || v.fract() != 0.0 || v.abs() > 9007199254740991.0 {
                return Err(E::custom(
                    "floating-point integer exceeds the exact safe range",
                ));
            }
            Ok(v as i64)
        }
    }
    d.deserialize_any(Integral)
}
pub(crate) fn unsigned<'de, D: serde::Deserializer<'de>>(d: D) -> Result<u64, D::Error> {
    let v = signed(d)?;
    u64::try_from(v).map_err(de::Error::custom)
}
pub(crate) fn optional_unsigned<'de, D: serde::Deserializer<'de>>(
    d: D,
) -> Result<Option<u64>, D::Error> {
    struct Optional;
    impl<'de> Visitor<'de> for Optional {
        type Value = Option<u64>;
        fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result {
            write!(f, "an optional exact nonnegative integer")
        }
        fn visit_none<E: de::Error>(self) -> Result<Self::Value, E> {
            Ok(None)
        }
        fn visit_unit<E: de::Error>(self) -> Result<Self::Value, E> {
            Ok(None)
        }
        fn visit_some<D: serde::Deserializer<'de>>(self, d: D) -> Result<Self::Value, D::Error> {
            unsigned(d).map(Some)
        }
    }
    d.deserialize_option(Optional)
}
