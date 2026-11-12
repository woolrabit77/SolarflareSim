use crate::{Region, RegionName};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct EntryDirection {
    pub samples: u64,
    pub ratio: f64,
    pub shell_weight: f64,
    #[serde(default)]
    pub unreliable_seed_count: u64,
    #[serde(default)]
    pub regions: BTreeMap<RegionName, Region>,
}
#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct EntryAssessment {
    pub status: String,
    pub minimum_samples_per_direction: u64,
    pub literature_comparison: String,
    pub north_samples: u64,
    pub south_samples: u64,
    pub north_ratio: f64,
    pub south_ratio: f64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub north_low_day_fraction: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub north_low_day_pass: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub south_low_day_fraction: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub south_low_day_pass: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub south_greater_than_north: Option<bool>,
}
pub fn assess_entry(north: &EntryDirection, south: &EntryDirection) -> EntryAssessment {
    let mut result = EntryAssessment {
        status: "표본 부족".into(),
        minimum_samples_per_direction: 50,
        literature_comparison: "미확인: 1.5 Rp 껍질과 같은 분모의 남북 IMF 관측 범위 없음".into(),
        north_samples: north.samples,
        south_samples: south.samples,
        north_ratio: north.ratio,
        south_ratio: south.ratio,
        north_low_day_fraction: None,
        north_low_day_pass: None,
        south_low_day_fraction: None,
        south_low_day_pass: None,
        south_greater_than_north: None,
    };
    if north.unreliable_seed_count > 0 || south.unreliable_seed_count > 0 {
        result.status = "수치 신뢰 부족".into();
        return result;
    }
    if north.samples < 50 || south.samples < 50 {
        return result;
    }
    if !north.ratio.is_finite() || !south.ratio.is_finite() {
        result.status = "분모 부족".into();
        return result;
    }
    if [north, south].iter().any(|d| {
        d.ratio < 0.0
            || !d.shell_weight.is_finite()
            || d.shell_weight < 0.0
            || d.samples > i64::MAX as u64
            || d.regions
                .values()
                .any(|r| !r.weight.is_finite() || r.weight < 0.0 || r.count > i64::MAX as u64)
    }) {
        result.status = "결과 오류".into();
        return result;
    }
    for (i, direction) in [north, south].iter().enumerate() {
        if direction.shell_weight <= 0.0 {
            result.status = "분모 부족".into();
            return result;
        }
        let fraction = direction
            .regions
            .get(&RegionName::LowDay)
            .map_or(0.0, |r| r.weight)
            / direction.shell_weight;
        if i == 0 {
            result.north_low_day_fraction = Some(fraction);
            result.north_low_day_pass = Some(fraction <= 0.1);
        } else {
            result.south_low_day_fraction = Some(fraction);
            result.south_low_day_pass = Some(fraction <= 0.1);
        }
    }
    let greater = south.ratio > north.ratio;
    result.south_greater_than_north = Some(greater);
    result.status = if greater
        && result.north_low_day_pass == Some(true)
        && result.south_low_day_pass == Some(true)
    {
        "기준 통과"
    } else {
        "기준 미달"
    }
    .into();
    result
}
