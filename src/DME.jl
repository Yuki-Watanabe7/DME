module DME

# === Public API ===
export
    # Data types
    DataFrequency,
    Annual,
    Quarterly,
    Monthly,
    DataSeries,
    MacroDataset,
    series_ids,
    get_series,
    nonmissing_values,
    missing_count,
    # FRED API client
    FredClient,
    fetch_fred_series,
    fetch_fred_dataset,
    # e-Stat API client
    EStatClient,
    fetch_estat_series,
    fetch_estat_dataset,
    # Data preprocessing
    fill_missing,
    drop_missing,
    apply_log,
    difference,
    pct_change,
    moving_average,
    standardize,
    trim_period,
    to_quarterly,
    to_annual,
    # Keen empirical dataset
    KeenSeriesSpec,
    keen_convert_value,
    keen_value_valid,
    KeenEmpiricalDataConfig,
    keen_us_default_config,
    KeenSeriesProvenance,
    KeenEmpiricalDataset,
    build_keen_empirical_dataset,
    KEEN_EMPIRICAL_METHODOLOGY_VERSION,
    # Generic economic-data-provider REST client (Issue #242 / P-2)
    DataProviderClient,
    fetch_provider_series,
    fetch_provider_catalog,
    # 金融ストレス観測 catalog/provider/diagnostics（Issue #260 Part B。CCC非依存）
    FINANCIAL_STRESS_CATALOG_VERSION,
    FINANCIAL_STRESS_ROLES,
    FinancialStressSeriesSpec,
    FINANCIAL_STRESS_SERIES_CATALOG,
    financial_stress_spec,
    FINANCIAL_STRESS_RAW_STATUSES,
    FinancialStressSeries,
    value_on_date,
    FinancialStressRawObservation,
    FinancialStressRawDataset,
    build_financial_stress_raw_dataset,
    AlignedDailySpread,
    aligned_daily_spread_bp,
    latest_aligned,
    cp_a2p2_minus_aa_bp,
    sofr_minus_iorb_bp,
    tgcr_minus_iorb_bp,
    sofr_minus_tgcr_bp,
    yield_shift_bps,
    long_rate_shift_components,
    # 2026-09 financial-instability live holdout（Issue #260 Part D。CCC非依存）
    FINANCIAL_INSTABILITY_HOLDOUT_VERSION,
    FINANCIAL_INSTABILITY_RULE_VERSION,
    FINANCIAL_INSTABILITY_STATUSES,
    FinancialInstabilityThresholds,
    TriggerState,
    trigger_state,
    WeakCreditState,
    WEAK_CREDIT_MEASURE,
    weak_credit_state,
    value_on_date_spread,
    FundingState,
    funding_state,
    BroadConditionsState,
    broad_conditions_state,
    ModelAmplificationState,
    model_amplification_state,
    MinskyDiagnosticState,
    minsky_diagnostic_state,
    FinancialInstabilityAssessment,
    FINANCIAL_INSTABILITY_CAVEATS,
    assess_financial_instability,
    financial_instability_assessment_to_dict,
    save_financial_instability_assessment,
    # pre/post-FOMC financial-instability holdout比較・handoff（Issue #271 Part C・Part D）
    FINANCIAL_INSTABILITY_COMPARISON_VERSION,
    FINANCIAL_INSTABILITY_COMPARISON_CONCLUSIONS,
    FINANCIAL_INSTABILITY_COMPARISON_CAVEATS,
    DimensionComparison,
    FinancialInstabilityComparison,
    compare_financial_instability_assessments,
    financial_instability_comparison_to_dict,
    save_financial_instability_comparison,
    FINANCIAL_INSTABILITY_HANDOFF_CLASSIFICATION,
    FinancialInstabilityHandoff,
    build_financial_instability_handoff,
    financial_instability_handoff_to_dict,
    save_financial_instability_handoff,
    # CCC empirical catalog (Issue #241 / P-1)
    CAPEX_CC_EMPIRICAL_INTEGRATION_VERSION,
    CAPEX_CC_SERIES_ROLES,
    CAPEX_CC_SOURCE_KINDS,
    CAPEX_CC_METHODOLOGY_KINDS,
    CAPEX_CC_OBSERVABILITY_CLASSES,
    CAPEX_CC_DAILY_REDUCTIONS,
    CapexSeriesSpec,
    CAPEX_CC_SERIES_CATALOG,
    capex_series_catalog,
    CapexProviderGap,
    CAPEX_CC_PROVIDER_GAPS,
    validate_capex_series_catalog,
    capex_series_catalog_to_dict,
    save_capex_series_catalog,
    # CCC raw provider observations (Issue #242 / P-2)
    CAPEX_CC_RAW_STATUSES,
    CapexRawObservation,
    CapexRawDataset,
    build_capex_raw_dataset,
    # CCC measurement / empirical dataset (Issue #243 / P-3)
    CapexMeasurement,
    CapexSampleWindow,
    CapexEmpiricalDataset,
    build_capex_empirical_dataset,
    capex_annual_to_quarterly,
    # Model type hierarchy
    AbstractMacroModel,
    RamseyModel,
    RBCModel,
    SolowModel,
    ISLMModel,
    ADASModel,
    NewKeynesianModel,
    VARModel,
    MundellFlemingModel,
    KeenModel,
    SIMModel,
    CapexCreditCycleModel,
    # Model metadata
    model_name,
    state_variables,
    control_variables,
    parameters,
    exogenous_variables,
    # Unified computation API
    steady_state,
    transition_path,
    simulate,
    impulse_response,
    # イベント・シナリオ実行層: version（Issue #197 / `E-1`、src/scenarios/macro_events.jl）
    MACRO_EVENT_CONTRACT_VERSION,
    SCENARIO_TIME_SEMANTICS_VERSION,
    MACRO_EVENT_RUNTIME_VERSION,
    EVENT_RULE_VERSION,
    CAPEX_CC_EVENT_MAPPING_VERSION,
    SCENARIO_ARTIFACT_SCHEMA_VERSION,
    # イベント・シナリオ実行層: 4層レコード型と共通下位構造
    AbstractMacroEvent,
    ObservedEvent,
    InterpretedSignal,
    ScenarioAssumption,
    AppliedModelInput,
    EventSource,
    EventProvenance,
    PersistenceSpec,
    EventTiming,
    # イベント・シナリオ実行層: 語彙
    MACRO_EVENT_TYPES,
    MACRO_EVENT_TARGET_CONCEPTS,
    MACRO_EVENT_SHAPES,
    MACRO_EVENT_APPLICATION_MODES,
    MACRO_EVENT_MAGNITUDE_SOURCES,
    MACRO_EVENT_LAYERS,
    MACRO_EVENT_WARNING_CODES,
    MACRO_EVENT_REJECTION_CODES,
    # イベント・シナリオ実行層: 検証
    validate_event,
    # イベント・シナリオ実行層: シナリオ集合・時間軸型（src/scenarios/scenario_time.jl・
    # scenario_types.jl。`CalendarQuarter`/`TimingRuleSet` は型、規則の実装は Issue #198）
    CalendarQuarter,
    TimingRuleSet,
    Scenario,
    ScenarioWarning,
    EventRejection,
    # イベント・シナリオ実行層: 暦四半期変換・時間形状（src/scenarios/scenario_time.jl、
    # Issue #198 / `E-2`）
    quarter_of,
    quarter_index,
    quarter_label,
    shock_shape_path,
    # イベント・シナリオ実行層: スケジューラ（src/scenarios/event_scheduler.jl、
    # Issue #198 / `E-2`）
    ScheduledEvent,
    EventLogEntry,
    EventSchedule,
    schedule_events,
    compose_exogenous_paths,
    # イベント・シナリオ実行層: イベント型レジストリ・実体経済イベント型5種（Issue #199 /
    # `E-3`）・信用・金融政策側イベント型4種（Issue #200 / `E-4`）（src/scenarios/
    # event_type_registry.jl）
    MacroEventTypeSpec,
    MACRO_EVENT_TYPE_REGISTRY,
    macro_event_type_spec,
    observed_event,
    interpreted_signal,
    scenario_assumption,
    macro_event_dedup_key,
    # 長期金利・funding-cost shock: 生データ分解・pass-through parameter・構築ヘルパ
    # （src/scenarios/long_rate_funding_shock.jl、Issue #260 Part A）
    FundingShockComponents,
    FundingShockPassThrough,
    FUNDING_SHOCK_PASS_THROUGH_VERSION,
    funding_shock_magnitude_bps,
    long_rate_funding_scenario_assumption,
    # Japan Fiscal Scenario Lab: scenario family × model capability / mapping contract
    # （src/scenarios/japan_fiscal_capability.jl、Issue #274）
    JAPAN_FISCAL_CAPABILITY_CONTRACT_VERSION,
    JAPAN_FISCAL_SCENARIO_FAMILIES,
    JAPAN_FISCAL_ASSUMPTION_CONCEPTS,
    JAPAN_FISCAL_OUTPUT_CONCEPTS,
    JAPAN_FISCAL_REPRESENTABILITY,
    JAPAN_FISCAL_ADOPTIONS,
    JAPAN_FISCAL_INPUT_KINDS,
    JAPAN_FISCAL_HORIZONS,
    JAPAN_FISCAL_CALIBRATION_BASES,
    JAPAN_FISCAL_CLAIM_LEVELS,
    JAPAN_FISCAL_GAP_RESOLUTIONS,
    JAPAN_FISCAL_CANDIDATE_MODELS,
    JAPAN_FISCAL_FRE_CONTEXT_ROLE,
    JAPAN_FISCAL_FORBIDDEN_MAGNITUDE_SOURCES,
    JAPAN_FISCAL_FORBIDDEN_MAGNITUDE_INPUT_FIELDS,
    JAPAN_FISCAL_ASSUMPTION_CONCEPT_REGISTRY,
    JAPAN_FISCAL_FAMILY_REGISTRY,
    JAPAN_FISCAL_MODEL_MAPPINGS,
    JAPAN_FISCAL_GAP_REGISTER,
    JapanFiscalAssumptionConcept,
    JapanFiscalInputMapping,
    JapanFiscalModelMapping,
    JapanFiscalScenarioFamilySpec,
    JapanFiscalGap,
    japan_fiscal_scenario_families,
    japan_fiscal_family_spec,
    japan_fiscal_assumption_concept,
    japan_fiscal_magnitude_source_allowed,
    japan_fiscal_accepted_concepts,
    japan_fiscal_unsupported_concepts,
    japan_fiscal_unsupported_outputs,
    japan_fiscal_model_mappings,
    japan_fiscal_model_mapping,
    japan_fiscal_representability,
    japan_fiscal_implementation_candidates,
    japan_fiscal_capability_matrix,
    japan_fiscal_gaps,
    japan_fiscal_gap,
    # Japan Fiscal Scenario Lab: claim-level / coverage 契約（downstream 伝播）
    # （src/scenarios/japan_fiscal_claim_contract.jl、Issue #285）
    JAPAN_FISCAL_CLAIM_CONTRACT_VERSION,
    JAPAN_FISCAL_DIAGNOSTICS,
    JAPAN_FISCAL_NUMERIC_SEMANTICS,
    JAPAN_FISCAL_CALIBRATION_GEOGRAPHIES,
    JAPAN_FISCAL_CHANNEL_STATUSES,
    JAPAN_FISCAL_FORBIDDEN_CLAIM_KINDS,
    JAPAN_FISCAL_FORBIDDEN_CLAIM_REASONS,
    JAPAN_FISCAL_HANDOFF_AUDIENCES,
    JAPAN_FISCAL_CLAIM_VIOLATION_CODES,
    JAPAN_FISCAL_CLAIM_LEVEL_REGISTRY,
    JAPAN_FISCAL_CHANNEL_REGISTRY,
    JAPAN_FISCAL_HANDOFF_REQUIREMENTS,
    JAPAN_FISCAL_CLAIM_UPGRADE_RULE,
    JapanFiscalClaimLevelSpec,
    JapanFiscalChannel,
    JapanFiscalCoverage,
    JapanFiscalClaimViolation,
    JapanFiscalHandoffRequirement,
    JapanFiscalClaimUpgradeRule,
    japan_fiscal_claim_level_spec,
    japan_fiscal_claim_level_permits,
    japan_fiscal_forbidden_diagnostics,
    japan_fiscal_calibration_geography,
    japan_fiscal_channels,
    japan_fiscal_channel,
    japan_fiscal_coverage,
    japan_fiscal_coverages,
    japan_fiscal_numeric_semantics_rank,
    japan_fiscal_forbidden_claims,
    japan_fiscal_validate_claims,
    japan_fiscal_handoff_requirements,
    japan_fiscal_downstream_contract,
    # Japan Fiscal Scenario Lab: scenario catalog・explicit assumption schema・
    # FRE context contract（src/scenarios/japan_fiscal_scenario_schema.jl、Issue #275）
    JAPAN_FISCAL_SCENARIO_SCHEMA_VERSION,
    JAPAN_FISCAL_FRE_REGIME_DETERMINATIONS,
    JAPAN_FISCAL_ASSUMPTION_SOURCES,
    JapanFiscalFREContext,
    JapanFiscalScenarioAssumption,
    JapanFiscalScenarioProvenance,
    JapanFiscalScenario,
    JapanFiscalScenarioCatalogEntry,
    japan_fiscal_assumption_direction,
    japan_fiscal_assumption_unit,
    japan_fiscal_fre_context_identity,
    japan_fiscal_assumption_set_hash,
    japan_fiscal_scenario_content_hash,
    japan_fiscal_scenario_catalog_entry,
    japan_fiscal_scenario_catalog,
    japan_fiscal_scenario_schema_contract,
    japan_fiscal_fre_context_from_dict,
    japan_fiscal_assumption_from_dict,
    japan_fiscal_scenario_from_dict,
    # Japan Fiscal Scenario Lab: model adapter・scenario runner・result artifact
    # （src/scenarios/adapters/japan_fiscal_model_adapters.jl・
    # src/scenarios/japan_fiscal_result.jl、Issue #276）
    JAPAN_FISCAL_ADAPTER_CONTRACT_VERSION,
    JAPAN_FISCAL_DEFAULT_HORIZON,
    JapanFiscalAppliedInput,
    JAPAN_FISCAL_MODEL_ADAPTERS,
    JAPAN_FISCAL_ADAPTER_IMPLEMENTED_CONCEPTS,
    JAPAN_FISCAL_RESULT_ARTIFACT_SCHEMA_VERSION,
    JAPAN_FISCAL_RESULT_ARTIFACT_JSON_SCHEMA,
    JAPAN_FISCAL_ARTIFACT_KINDS,
    JAPAN_FISCAL_REJECTION_CODES,
    JAPAN_FISCAL_ASSUMPTION_STATES,
    JAPAN_FISCAL_MODEL_INPUT_TREATMENTS,
    JapanFiscalAssumptionDisposition,
    JapanFiscalComparisonDiagnostics,
    JapanFiscalScenarioResult,
    JapanFiscalScenarioRejection,
    japan_fiscal_assumption_disposition,
    japan_fiscal_run,
    japan_fiscal_scenario_result_from_dict,
    japan_fiscal_scenario_rejection_from_dict,
    japan_fiscal_artifact_from_dict,
    japan_fiscal_result_artifact_contract,
    save_japan_fiscal_scenario_result,
    # Japan Fiscal Scenario Lab: deterministic E2E・consumer handoff bundle・replay
    # （src/scenarios/japan_fiscal_handoff.jl、Issue #277）
    JAPAN_FISCAL_HANDOFF_SCHEMA_VERSION,
    JAPAN_FISCAL_HANDOFF_JSON_SCHEMA,
    JAPAN_FISCAL_SCENARIO_JSON_SCHEMA,
    JAPAN_FISCAL_HANDOFF_NEGATIVE_KINDS,
    JAPAN_FISCAL_HANDOFF_CASE_TAGS,
    JapanFiscalHandoffCase,
    JapanFiscalHandoffBundle,
    JapanFiscalReplayReport,
    japan_fiscal_handoff_case_summary,
    japan_fiscal_handoff_negative_artifacts,
    build_japan_fiscal_handoff,
    write_japan_fiscal_handoff,
    load_japan_fiscal_handoff,
    replay_japan_fiscal_handoff_case,
    japan_fiscal_handoff_derived_tags,
    japan_fiscal_preflight,
    # Japan Fiscal Scenario Lab: FRE acceptance artifact reader・scenario set・batch command
    # （src/scenarios/japan_fiscal_fre_acceptance.jl・japan_fiscal_scenario_set.jl・
    # src/batch/japan_fiscal_command.jl、Issue #316・#317、ADR 0030）
    JAPAN_FISCAL_FRE_ACCEPTANCE_ARTIFACT_VERSIONS,
    JAPAN_FISCAL_FRE_SNAPSHOT_SCHEMA_VERSIONS,
    JAPAN_FISCAL_FRE_SNAPSHOT_ID_PREFIX,
    japan_fiscal_fre_semantic_digest,
    japan_fiscal_fre_context_from_acceptance,
    JAPAN_FISCAL_SCENARIO_SET_SCHEMA_VERSION,
    JAPAN_FISCAL_SCENARIO_SET_JSON_SCHEMA,
    JAPAN_FISCAL_SCENARIO_SET_REPORT_SCHEMA_VERSION,
    JAPAN_FISCAL_SCENARIO_SET_REPORT_JSON_SCHEMA,
    JAPAN_FISCAL_SCENARIO_SET_MAX_CELLS,
    JAPAN_FISCAL_SCENARIO_SET_MAX_HORIZON,
    JapanFiscalScenarioSetCell,
    JapanFiscalScenarioSet,
    japan_fiscal_scenario_set_from_dict,
    read_japan_fiscal_scenario_set,
    japan_fiscal_scenario_set_case_id,
    japan_fiscal_scenario_set_with_fre_context,
    japan_fiscal_scenario_set_cases,
    japan_fiscal_scenario_set_report,
    # PNE sector-output-path の受理・cross-model mapping artifact・互換性判定
    # （src/scenarios/pne_sector_output_path.jl・cross_model_mapping.jl・
    # cross_model_compatibility.jl、Issue #281 / `PN-1`。設計 docs/architecture/
    # pne_sector_output_integration.md・ADR 0024）
    CROSS_MODEL_INPUT_CONTRACT_VERSION,
    PNE_SECTOR_OUTPUT_PATH_CONTRACT,
    PNE_SECTOR_OUTPUT_PATH_ACCEPTED_SCHEMA_VERSIONS,
    PNE_RATIO_ABS_TOL,
    PNE_PERIOD_UNITS,
    PNE_ESTIMATION_STATUSES,
    PNE_ARTIFACT_STATUSES,
    PNE_WARNING_SEVERITIES,
    PNE_DECODE_ERROR_CODES,
    UPSTREAM_MODEL_DERIVED_RESULT_ROLE,
    PNEGeography,
    PNEClassification,
    PNEQuantity,
    PNESectorSeries,
    PNETimeAxis,
    PNEWarning,
    PNEUnsupportedReason,
    PNESourceReference,
    PNEProducer,
    PNESourceProvenance,
    PNESectorOutputPath,
    pne_sector_output_path_from_dict,
    load_pne_sector_output_path,
    pne_sector,
    pne_sector_ids,
    pne_is_synthetic_source,
    UpstreamModelArtifactRef,
    upstream_artifact_ref,
    upstream_artifact_ref_to_dict,
    CROSS_MODEL_MAPPING_SCHEMA_VERSION,
    CROSS_MODEL_TARGET_PROFILE_VERSION,
    CCC_CROSS_MODEL_MAPPING_VERSION,
    CROSS_MODEL_TRANSMISSION_MODES,
    ACCEPTED_CROSS_ECONOMY_TRANSMISSION_CONTRACTS,
    CROSS_MODEL_TARGET_CONCEPTS,
    CROSS_MODEL_WEIGHT_BASES,
    CROSS_MODEL_VALUE_SEMANTICS,
    CROSS_MODEL_CLAIM_SCOPES,
    CROSS_MODEL_AGGREGATION_RULES,
    CROSS_MODEL_UNCOVERED_SHARE_TREATMENT,
    CrossModelGeographyRef,
    CrossModelClassificationRef,
    CrossEconomyTransmissionRef,
    CrossModelTransmission,
    CrossModelGroupMember,
    CrossModelWeightProvenance,
    CrossModelMappingGroup,
    CrossModelTimeMapping,
    CrossModelMapping,
    cross_model_mapping_from_dict,
    load_cross_model_mapping,
    cross_model_mapping_to_dict,
    cross_model_mapping_hash,
    CrossModelTargetProfile,
    CROSS_MODEL_TARGET_PROFILES,
    cross_model_target_profile,
    cross_model_accepted_concepts,
    CROSS_MODEL_COMPATIBILITY_REPORT_SCHEMA_VERSION,
    CROSS_MODEL_REJECTION_CODES,
    CROSS_MODEL_WARNING_CODES,
    CROSS_MODEL_STAGES,
    CrossModelRejection,
    CrossModelWarning,
    CrossModelGroupCoverage,
    CrossModelCompatibilityReport,
    check_cross_model_compatibility,
    cross_model_compatibility_report_to_dict,
    cross_model_compatibility_report_hash,
    MappedGroupPath,
    apply_cross_model_mapping,
    mapped_group_path_to_dict,
    # 上流モデル由来入力・CCC cross-model adapter・cross-model 実行/保存/replay
    # （src/scenarios/cross_model_input.jl・
    # src/scenarios/adapters/capex_credit_cycle_cross_model_adapter.jl・
    # src/scenarios/cross_model_runner.jl、Issue #282 / `PN-2`）
    MODEL_DERIVED_INPUT_ORIGIN,
    MODEL_DERIVED_INPUT_ID_PREFIX,
    MODEL_DERIVED_INPUT_TIMING_BASES,
    MODEL_DERIVED_INPUT_POST_HORIZON,
    ModelDerivedInput,
    build_model_derived_inputs,
    upstream_artifact_ref_from_dict,
    model_derived_input_to_dict,
    model_derived_input_from_dict,
    cross_model_input_set_hash,
    CrossModelMappingRule,
    CCC_CROSS_MODEL_MAPPING_RULES,
    CCC_CROSS_MODEL_EXOGENOUS_COVERAGE,
    map_model_derived_input,
    CROSS_MODEL_SCENARIO_ARTIFACT_SCHEMA_VERSION,
    CROSS_MODEL_METADATA_KEYS,
    CrossModelProvenance,
    CrossModelScenarioRun,
    run_cross_model_scenario,
    cross_model_input_summary,
    save_cross_model_scenario_artifact,
    load_cross_model_scenario,
    replay_cross_model_scenario,
    # CCC: 構築・較正（部門別CAPEX・信用循環モデル、src/models/capex_credit_cycle.jl）
    CAPEX_CREDIT_CYCLE_MODEL_VERSION,
    CapexCreditCycleTargets,
    capex_credit_cycle_default_targets,
    capex_credit_cycle_model,
    CapexSectorSets,
    # CCC: 実行
    CapexCreditCycleOptions,
    CapexCreditCycleRun,
    capex_run,
    capex_steady_state_report,
    CapexSteadyStateReport,
    passed,
    # CCC: シナリオ（src/analysis/capex_credit_cycle_scenarios.jl）
    CAPEX_CC_SCENARIO_IDS,
    CapexShockSpec,
    CapexScenario,
    capex_scenario,
    capex_exogenous_paths,
    # CCC: 会計（src/analysis/capex_credit_cycle_accounting.jl）
    CAPEX_CC_ACCOUNTING_VERSION,
    CAPEX_CC_ACCOUNTING_CHECKS,
    capex_accounting_snapshots,
    validate_capex_accounting,
    # CCC: 診断層（src/analysis/capex_credit_cycle_diagnostics.jl、Issue #183 / `I-5`）
    CapexDiagnosticThresholds,
    CapexDiagnostics,
    CAPEX_CC_FUNDING_PRESSURE_LABELS,
    CAPEX_CC_NL_IDS,
    CAPEX_CC_LOOP_IDS,
    CAPEX_CC_LOOP_GAIN_IDS,
    CAPEX_CC_COUNTERFACTUAL_KINDS,
    capex_diagnostics,
    capex_counterfactual,
    capex_label_sensitivity,
    # CCC: 実証較正層（src/analysis/capex_credit_cycle_calibration.jl、Issue #244 / `P-4`）
    CAPEX_CC_CALIBRATION_VERSION,
    CAPEX_CC_TARGET_SOURCE_KINDS,
    CAPEX_CC_PARAMETER_CLASSES,
    CAPEX_CC_PARAMETER_DICT_PLACEHOLDERS,
    CAPEX_CC_STRUCTURAL_OVERRIDABLE,
    CapexTargetSpec,
    CapexEmpiricalCalibration,
    capex_parameter_class,
    capex_parameter_provenance,
    build_capex_steady_state_targets,
    calibrate_capex_credit_cycle,
    capex_calibration_to_dict,
    save_capex_calibration,
    # CCC: 実証識別層（src/analysis/capex_credit_cycle_identification.jl、Issue #245 / `P-5`）
    CAPEX_CC_IDENTIFICATION_VERSION,
    CAPEX_CC_IDENTIFICATION_STATUSES,
    CAPEX_CC_WEAK_ID_ACTIONS,
    CAPEX_CC_IDENTIFICATION_RISKS,
    CAPEX_CC_ESTIMATION_BLOCKS,
    CapexIdentificationConfig,
    CapexEstimationBlockSpec,
    CapexIdentificationDiagnostic,
    validate_capex_estimation_blocks,
    capex_estimation_block,
    diagnose_capex_identification,
    capex_identification_to_dict,
    save_capex_identification,
    # CCC: 実証推定層（src/analysis/capex_credit_cycle_estimation.jl、Issue #246 / `P-6`）
    CAPEX_CC_ESTIMATION_VERSION,
    CAPEX_CC_ESTIMATION_STATUSES,
    CAPEX_CC_PARAMETER_SET_KINDS,
    CAPEX_CC_EST_PARAM_BOUNDS,
    CapexEstimationConfig,
    CapexBlockEstimate,
    CapexBlockEstimateStart,
    CapexParameterSet,
    capex_est_param_bounds,
    capex_equation_residual,
    estimate_capex_block,
    capex_parameter_set,
    capex_estimation_config_to_dict,
    capex_estimation_config_from_dict,
    capex_block_estimate_to_dict,
    capex_parameter_set_to_dict,
    save_capex_parameter_set,
    save_capex_block_estimate,
    # CCC: 履歴再生候補選定層（src/analysis/capex_credit_cycle_history.jl、Issue #247 / `P-7`）
    CAPEX_CC_HISTORY_VERSION,
    CAPEX_CC_EPISODE_IDS,
    CAPEX_CC_EPISODE_STATUSES,
    CAPEX_CC_NC_IDS,
    CAPEX_CC_SPECIAL_FACTOR_KINDS,
    CAPEX_CC_EXPECTED_DIAGNOSTIC_LABELS,
    CAPEX_CC_EPISODE_REQUIRED_MODEL_VARS,
    CAPEX_CC_NC2_SERIES,
    CAPEX_CC_EPISODE_SPECS,
    CapexHistoricalEpisodeSpec,
    CapexEpisodeAssessment,
    assess_capex_episodes,
    capex_episode_spec_to_dict,
    capex_episode_assessment_to_dict,
    save_capex_episode_assessment,
    # CCC: 履歴再生実行層（src/analysis/capex_credit_cycle_historical_replay.jl、Issue #248 / `P-8`）
    CAPEX_CC_HISTORICAL_REPLAY_VERSION,
    CAPEX_CC_REPLAY_STATUSES,
    CapexReplayOptions,
    CapexHistoricalReplayRun,
    capex_historical_replay,
    capex_replay_model,
    capex_historical_replay_run_to_dict,
    save_capex_historical_replay_run,
    # CCC: 履歴再生の dimension 別検証（src/analysis/capex_credit_cycle_empirical_validation.jl、
    # Issue #249 / `P-9`）
    CAPEX_CC_EMPIRICAL_VALIDATION_VERSION,
    CAPEX_CC_VALIDATION_DIMENSIONS,
    CAPEX_CC_METRIC_APPLICABILITY,
    CAPEX_CC_VALIDATION_STATUSES,
    CAPEX_CC_PROPAGATION_PATH,
    CAPEX_CC_EMPIRICAL_VALIDATION_CAVEATS,
    CapexSeriesFit,
    CapexEmpiricalValidationReport,
    validate_capex_empirical,
    capex_empirical_validation_report_to_dict,
    save_capex_empirical_validation_report,
    # CCC: イベント mapping adapter（src/scenarios/adapters/capex_credit_cycle_event_adapter.jl、
    # Issue #201 / `E-5`）
    EventMappingRule,
    CAPEX_CC_EVENT_MAPPING_RULES,
    map_event,
    capex_scenario_assumptions,
    # イベント・シナリオ実行層: 実行 API（src/scenarios/scenario_types.jl・scenario_runner.jl、
    # Issue #202 / `E-6`）
    SCENARIO_EXECUTION_STATUSES,
    ScenarioRunOptions,
    ScenarioProvenance,
    ScenarioRun,
    run_scenario,
    # イベント・シナリオ実行層: 監査・再現（src/scenarios/scenario_provenance.jl・
    # scenario_serialization.jl、Issue #203 / `E-7`）
    scenario_event_log,
    event_set_hash,
    scenario_content_hash,
    scenario_to_dict,
    scenario_from_dict,
    save_scenario_artifact,
    load_scenario,
    replay_scenario,
    # イベント・シナリオ実行層: シナリオ比較診断（src/analysis/scenario_diagnostics.jl、
    # Issue #204 / `E-8`）
    ScenarioDiagnosticThresholds,
    ScenarioComparisonDiagnostics,
    scenario_comparison,
    scenario_timing_sensitivity,
    scenario_magnitude_sensitivity,
    # CCC: 実証robustness/sensitivity層（src/analysis/capex_credit_cycle_empirical_sensitivity.jl、
    # Issue #250 / `P-10`）
    CAPEX_CC_EMPIRICAL_SENSITIVITY_VERSION,
    CAPEX_CC_SENSITIVITY_AXES,
    CAPEX_CC_SENSITIVITY_VARIANT_STATUSES,
    CAPEX_CC_SENSITIVITY_STABILITY_DIMENSIONS,
    CAPEX_CC_EMPIRICAL_SENSITIVITY_CAVEATS,
    EmpiricalSensitivitySpec,
    EmpiricalSensitivityVariantResult,
    EmpiricalRobustnessReport,
    capex_empirical_sensitivity_suite,
    capex_empirical_sensitivity_report_to_dict,
    save_capex_empirical_sensitivity_report,
    # CCC: 実証統合デモ・artifact/report層（src/analysis/capex_credit_cycle_empirical_artifact.jl、
    # Issue #251 / `P-11`）
    CAPEX_CC_EMPIRICAL_ARTIFACT_VERSION,
    capex_raw_dataset_to_dict,
    save_capex_raw_dataset,
    capex_measurement_manifest_to_dict,
    save_capex_measurement_manifest,
    capex_empirical_artifact_to_dict,
    save_capex_empirical_artifact,
    load_capex_empirical_artifact,
    capex_empirical_report,
    save_capex_empirical_report,
    # New Keynesian: 期待インフレ率パス・level 復元（Issue #159）
    nk_expected_inflation_path,
    nk_inflation_level,
    nk_nominal_rate_level,
    # Result type
    SimulationResult,
    variable_names,
    nperiods,
    to_simulation_result,
    summarize_result,
    # Data comparison
    ComparisonResult,
    compare_with_data,
    to_data_comparison_summary,
    # Data comparison v2（日付・単位・概念対応・比較可能性を明示）
    ComparisonSpec,
    VariableComparisonMapping,
    AlignmentResult,
    ComparabilityAssessment,
    ComparisonResultV2,
    compare_results_v2,
    # JSON canonicalization (RFC 8785 JCS, src/artifacts/json_canonical.jl)
    canonical_json_bytes,
    canonical_json_string,
    sha256_hex_of_canonical,
    # Real-rate model artifact (Issue #159 / economic-data-provider ADR 006 準拠,
    # src/artifacts/real_rate_model_artifact.jl, real_rate_model_artifact_export.jl)
    REAL_RATE_ARTIFACT_SCHEMA_VERSION,
    ModelIdentity,
    ParameterSet,
    Calibration,
    InputSource,
    InputSnapshot,
    RunIdentity,
    Timing,
    ModelPeriod,
    Horizon,
    horizon_not_applicable,
    horizon_expectation,
    Derivation,
    Provenance,
    ModelObservation,
    RealRateModelArtifact,
    compute_artifact_id,
    real_rate_model_artifact_from_dict,
    real_rate_model_artifact_from_json,
    real_rate_model_artifact,
    save_real_rate_model_artifact,
    load_real_rate_model_artifact,
    # Julia品質Export Contract v1（Issue #207、src/quality/quality_export.jl）
    QUALITY_EXPORT_SCHEMA,
    QUALITY_EXPORT_DEFAULT_PRODUCER_NAME,
    QUALITY_EXPORT_DEFAULT_PRODUCER_VERSION,
    QUALITY_EXPORT_TOOL_STATUSES,
    QUALITY_EXPORT_RESERVED_TOOL_NAMES,
    QualityExportProducer,
    QualityExportPackage,
    QualityExportRepository,
    QualityToolError,
    QualityToolExecution,
    QualityExport,
    quality_tool_not_run,
    quality_export_package_identity,
    quality_export_from_dict,
    quality_export_from_json,
    save_quality_export,
    load_quality_export,
    quality_export_with_tool,
    redact_secrets,
    # Pkg.test/Aqua.jl/JuliaFormatter.jl 実測結果の構造化（Issue #208、src/quality/quality_capture.jl）
    quality_tool_pkgtest_result,
    QualityAquaCheck,
    quality_tool_aqua_result,
    quality_tool_formatter_result,
    # Coverage.jl 実測結果の構造化（Issue #209、src/quality/quality_capture.jl）
    QUALITY_COVERAGE_TARGET_PATHS,
    QUALITY_COVERAGE_EXCLUDED_PATHS,
    quality_tool_coverage_result,
    # JET.jl 実測結果の構造化（Issue #211、src/quality/quality_capture.jl）
    QUALITY_JET_SEVERITIES,
    QUALITY_JET_SEVERITY_MAP,
    QUALITY_JET_ANALYSIS_MODES,
    quality_jet_finding_severity,
    QualityJetFinding,
    quality_jet_stable_finding_ids,
    quality_tool_jet_result,
    # BenchmarkTools.jl 実測結果の構造化（Issue #212、src/quality/quality_capture.jl）
    QUALITY_BENCHMARK_REGRESSION_STATUSES,
    QUALITY_BENCHMARK_UNAVAILABLE_REASONS,
    QUALITY_BENCHMARK_DEFAULT_MARGIN_PERCENT,
    QUALITY_BENCHMARK_BASELINE_SOURCES,
    quality_benchmark_environment_key,
    quality_benchmark_delta_percent,
    quality_benchmark_regression_status,
    QualityBenchmarkResult,
    QualityBenchmarkBaselineRef,
    quality_tool_benchmark_result,
    # Documenter.jl ビルド結果の構造化（Issue #213、src/quality/quality_capture.jl）
    QUALITY_DOCS_BUILD_STATUSES,
    QUALITY_DOCS_MESSAGE_LEVELS,
    QUALITY_DOCS_ERROR_CATEGORIES,
    QUALITY_DOCS_MESSAGE_LIMIT,
    QUALITY_DOCS_MESSAGE_MAX_CHARS,
    QualityDocsMessage,
    quality_docs_build_status,
    quality_tool_documenter_result,
    # Stable orchestration CLI (Issue #220, src/cli.jl)
    dme_main,
    # SFC accounting primitives (src/sfc/)
    SFCSector,
    SFCInstrument,
    BalanceSheetMatrix,
    TransactionFlowMatrix,
    SFCPeriodSnapshot,
    SFCMethodologyMetadata,
    SFCResult,
    holding,
    flow_value,
    net_worth,
    total_assets,
    total_liabilities,
    zero_valuation,
    sfc_result_from_dict,
    sfc_result_from_json,
    save_sfc_result,
    load_sfc_result,
    SFC_CONTRACT_VERSION,
    SFC_SECTOR_TYPES,
    SFC_SIGN_CONVENTIONS,
    SFC_TIME_CONVENTIONS,
    # SFC accounting validation engine (src/analysis/sfc_accounting.jl)
    SFC_ACCOUNTING_METHODOLOGY_VERSION,
    AccountingCheckStatus,
    acc_pass,
    acc_warning,
    acc_fail,
    acc_invalid,
    accounting_status_label,
    AccountingViolation,
    AccountingCheckReport,
    accounting_passed,
    validate_sfc_accounting,
    # SIM 型 SFC モデルの adapter（src/analysis/sfc_sim_adapter.jl）
    SIM_SFC_MODEL_VERSION,
    sfc_result,
    # Visualization
    plot_result,
    plot_irf,
    plot_comparison,
    # Solver options
    SolverOptions,
    ValueIterationOptions,
    ODESolverOptions,
    # Minsky financing regime diagnostics (Keen model)
    FinancingRegime,
    unlevered,
    hedge,
    speculative,
    ponzi,
    invalid,
    FinancingRegimeConfig,
    FinancingRegimeObservation,
    FinancingRegimeTransition,
    FinancingRegimeDiagnostics,
    classify_financing_regime,
    diagnose_financing_regime,
    # Minsky continuous diagnostics & summary (Keen model)
    DivergenceStatus,
    no_divergence,
    divergence_onset,
    divergence_continued,
    MinskyDiagnosticObservation,
    MinskyDiagnosticsResult,
    MinskyDiagnosticsSummary,
    MinskyDiagnosticsComparison,
    minsky_diagnostics,
    minsky_diagnostics_summary,
    minsky_diagnostics_comparison,
    # Keen 限定キャリブレーション（ODE residual）
    KEEN_CALIBRATION_METHODOLOGY_VERSION,
    KEEN_LITERATURE_PARAMS,
    keen_literature_params,
    KeenCalibrationConfig,
    KeenCalibrationStart,
    KeenCalibrationResult,
    keen_default_calibration_config,
    calibrate_keen,
    keen_calibration_config_to_dict,
    keen_calibration_config_from_dict,
    keen_calibration_to_dict,
    save_keen_calibration,
    save_keen_calibration_config,
    load_keen_calibration_config,
    # Keen 実証バリデーション・感応度分析
    KEEN_VALIDATION_METHODOLOGY_VERSION,
    KEEN_VALIDATION_CAVEATS,
    KeenVariableMetrics,
    KeenSensitivityScenario,
    KeenValidationConfig,
    keen_default_validation_config,
    KeenPeriodEvaluation,
    KeenRegimeComparison,
    KeenSensitivityResult,
    KeenTrajectoryBundle,
    KeenValidationResult,
    validate_keen,
    keen_validation_to_dict,
    save_keen_validation,
    keen_empirical_report,
    save_keen_empirical_report,
    # Keen 実証比較可視化
    plot_keen_empirical_trajectories,
    plot_keen_regime_comparison,
    plot_keen_sensitivity,
    # Minsky visualization (Keen model)
    plot_financing_regimes,
    plot_minsky_diagnostics,
    plot_minsky_scenario_comparison,
    # CCC: 可視化（src/analysis/capex_credit_cycle_visualization.jl、Issue #185 / `I-7`）
    plot_capex_series,
    CAPEX_CC_SECTOR_SERIES_CONCEPTS,
    plot_capex_sector_series,
    CAPEX_CC_SCENARIO_COMPARISON_VARS,
    plot_capex_scenario_comparison,
    plot_capex_diagnostic_label,
    plot_capex_funding_pressure,
    # LLM context types
    ModelMetadata,
    SimulationResultSummary,
    DataComparisonSummary,
    Caveats,
    DocsExcerpts,
    AnalysisContext,
    to_dict,
    to_json,
    to_compact_dict,
    # Keen 実証 AI コンテキスト（ADR 0005）
    KEEN_AI_CONTEXT_CONTRACT_VERSION,
    KEEN_AI_PROMPT_VERSION,
    KEEN_EVIDENCE_CATEGORIES,
    DME_EVIDENCE_CATEGORIES,
    EvidenceSource,
    ExplanationWarning,
    AnalysisScope,
    ObservedSeriesSummary,
    MethodologySummary,
    CalibrationSummary,
    ModelOutputSummary,
    ValidationVariableFit,
    ValidationEvaluationSummary,
    ValidationSummary,
    RegimeDiagnosticSummary,
    SensitivitySummary,
    LimitationSummary,
    KeenEmpiricalContext,
    # LLM doc context (軽量RAG)
    build_docs_excerpts,
    # LLM prompt generation
    ExplainResultOutput,
    build_explain_prompt,
    explain_result,
    ExplainDataComparisonOutput,
    build_data_comparison_prompt,
    explain_data_comparison,
    # Keen 実証結果の根拠付き説明 API（ADR 0005 §4）
    KEEN_AI_OUTPUT_CONTRACT_VERSION,
    KEEN_EPISTEMIC_STATUSES,
    KEEN_SECTION_STATUSES,
    KEEN_OUTPUT_SECTION_ORDER,
    EvidenceClaim,
    ExplanationSection,
    KeenEmpiricalExplanationOutput,
    build_keen_empirical_prompt,
    explain_keen_empirical_result,
    parse_keen_empirical_response,
    # クロスモデル推論層（#132 / ADR 0006）
    CROSS_MODEL_CONTEXT_CONTRACT_VERSION,
    CROSS_MODEL_PROMPT_VERSION,
    CROSS_MODEL_OUTPUT_CONTRACT_VERSION,
    CROSS_MODEL_CONCEPTS,
    CROSS_MODEL_TREATMENTS,
    CROSS_MODEL_MAPPING_TYPES,
    CROSS_MODEL_OUTPUT_SECTION_ORDER,
    ModelConceptCoverage,
    ModelConceptMapping,
    derive_concept_mapping,
    MODEL_CONCEPT_REGISTRY,
    model_concept_coverage,
    CrossModelComparisonContext,
    build_cross_model_comparison_context,
    insufficient_comparability_concepts,
    CrossModelReasoningOutput,
    build_cross_model_prompt,
    explain_cross_model_comparison,
    parse_cross_model_response,
    coverage_concept_definitions,
    # Keen–SFC 概念対応・非対応と比較レポート（#151 / Phase 5）
    KEEN_SFC_COMPARISON_CONTRACT_VERSION,
    KEEN_SFC_MODELS,
    KEEN_SFC_CONCEPTS,
    KEEN_SFC_CONCEPT_LABELS,
    KEEN_SFC_SOURCE_IDS,
    KeenSFCConceptCorrespondence,
    KEEN_SFC_CONCEPT_CORRESPONDENCES,
    keen_sfc_correspondences,
    keen_sfc_concept_mapping,
    keen_sfc_concept_mappings,
    keen_sfc_sim_unavailable_indicators,
    keen_sfc_mechanism_diff,
    keen_sfc_suitable_questions,
    keen_sfc_minsky_gaps,
    build_keen_sfc_comparison_context,
    KeenSFCComparisonReport,
    compare_keen_sfc,
    explain_keen_sfc_comparison,
    # モデル能力プロファイル・概念定義 metadata（#149 / Phase 5）
    MODEL_CAPABILITY_CONTRACT_VERSION,
    CAPABILITY_TIME_REPRESENTATIONS,
    CAPABILITY_APIS,
    CAPABILITY_SECTORS,
    CAPABILITY_INSTRUMENTS,
    CAPABILITY_ACCOUNTING_CLOSURES,
    CAPABILITY_TREATMENTS,
    CAPABILITY_EXPECTATIONS,
    CAPABILITY_OPTIMIZATION,
    CAPABILITY_EQUILIBRIUM_CONCEPTS,
    CONCEPT_KINDS,
    CONCEPT_TIMINGS,
    CONCEPT_ENDOGENEITY,
    CONCEPT_OBSERVABILITY,
    ModelCapabilityProfile,
    ModelConceptDefinition,
    supports_api,
    has_sector,
    has_instrument,
    concept_definitions_equivalent,
    model_symbol,
    MODEL_CAPABILITY_REGISTRY,
    MODEL_CONCEPT_DEFINITION_REGISTRY,
    model_capabilities,
    concept_definitions,
    model_capability_profile_from_dict,
    model_capability_profile_from_json,
    model_concept_definition_from_dict,
    model_concept_definition_from_json,
    # LLM provider abstraction
    LLMProviderError,
    LLMRequest,
    LLMResponse,
    AbstractLLMProvider,
    MockLLMProvider,
    OpenAIProvider,
    complete,
    create_provider,
    complete_from_prompt
# Internal API (not exported): calc_ep, find_path, solve_by_nlvar,
#   simulate_by_nlvar, solve_rbc, shock,
#   islm_equilibrium, islm_policy_shock,
#   adas_equilibrium, adas_shock_compare,
#   nk_msv_response, nk_irf_compare,
#   mf_equilibrium, mf_policy_shock,
#   keen_rhs, keen_rk4_step, keen_diverged, keen_scenario_comparison
#   _classify_financing_regime, _diagnose_from_series
#   _keen_build_pairs, _keen_objective, _keen_model_from_params, _nelder_mead,
#   _keen_weights, _keen_invalid_penalty, _keen_lcg, _keen_rand, _keen_dataset_metadata
#   _keen_variable_metrics, _keen_corr, _keen_turning_points, _keen_predict_over,
#   _keen_evaluate_model, _keen_run_sensitivity, _keen_model_diagnostics,
#   _keen_full_trajectory, _keen_json_safe, _keen_series_report,
#   _keen_add_split_marker!
#   _contiguous_regime_runs, _clip_ratio_for_plot, _minsky_diagnostic_panel,
#   _check_comparable_minsky_configs
#   _load_fred_fixture, _fetch_fred_live, _parse_fred_json,
#   _parse_fred_observations, _fred_date_to_label, _detect_frequency,
#   _build_fred_url, _http_get
#   _load_estat_fixture, _fetch_estat_live, _parse_estat_json,
#   _build_estat_time_map, _parse_estat_values, _estat_code_to_label,
#   _estat_detect_frequency, _estat_parse_value, _build_estat_url, _estat_http_get
# Access via DME.xxx if needed for advanced use.

using LinearAlgebra
using NLsolve
using JuMP
using Ipopt
using Plots
using Interpolations
using Logging
using Downloads
using Dates
using SHA

# JSON の読み書きヘルパ（Issue #300。JSON.jl を直接呼ぶ箇所をここへ集約する）
include("./artifacts/json_io.jl")

# Data types: external data standard types
include("./data/data_series.jl")
include("./data/preprocess.jl")
include("./data/fred.jl")
include("./data/estat.jl")
include("./data/data_provider.jl")

# 金融ストレス観測（CCC OAS・broad HY OAS・SOFR・TGCR・IORB・長期名目/実質金利・
# inflation compensation、Issue #260 Part B）。CCC非依存の独立した小さい catalog/provider
# であり、data_provider.jl の DataProviderClient（EDP汎用REST client）を再利用するのみで
# CCC固有型（CapexSeriesSpec 等）には依存しない。data_provider.jl の後、
# capex_credit_cycle_catalog.jl の前に置くが、依存関係上どちらでもよい。
include("./data/financial_stress_catalog.jl")
include("./data/financial_stress_provider.jl")

include("./data/capex_credit_cycle_catalog.jl")
include("./data/capex_credit_cycle_provider.jl")
include("./data/capex_credit_cycle_measurements.jl")
include("./data/keen_empirical.jl")

# Numerical utilities: grid types and interpolation
include("./numerics/grids.jl")
include("./numerics/interpolation.jl")

# Core abstractions: model interface, solver options
include("./core/model_interface.jl")
include("./core/solver_options.jl")

# イベント・シナリオ実行層の共通型（Issue #197 / `E-1`。統合設計 §4.1-4.2 の配置決定に従い
# models/ ブロックより前に置く純粋な共通層。stdlib Dates 以外へ依存しない。
# macro_events.jl（4層レコード型・語彙定数・PersistenceSpec・EventTiming）→ scenario_time.jl
# （CalendarQuarter・TimingRuleSet の型・暦四半期変換・時間形状6種。`shock_shape_path`/
# `resolve_t_apply` が macro_events.jl の型に依存するため #198 実装時にこの順へ修正した。
# macro_events.jl は scenario_time.jl の型を参照しないため安全）→ scenario_types.jl（Scenario・
# ScenarioWarning・EventRejection）→ event_scheduler.jl（全順序・固定順合成・schedule_events、
# Issue #198 / `E-2`）→ event_type_registry.jl（イベント型レジストリ・実体経済イベント型5種
# [Issue #199 / `E-3`]・信用・金融政策側イベント型4種 [Issue #200 / `E-4`]・型別 smart
# constructor。macro_events.jl の語彙定数・内部語彙のみに依存する）の順に依存する）
include("./scenarios/macro_events.jl")
include("./scenarios/scenario_time.jl")
include("./scenarios/scenario_types.jl")
include("./scenarios/event_scheduler.jl")
include("./scenarios/event_type_registry.jl")

# 長期金利・funding-cost shockの生データ分解と `:LongRateFundingShock` 構築ヘルパ
# （Issue #260 Part A）。`event_type_registry.jl` の `scenario_assumption` smart constructor に
# 依存するため、その後に include する。
include("./scenarios/long_rate_funding_shock.jl")

# Model implementations
include("./models/ramsey.jl")
include("./models/rbc.jl")
include("./models/solow.jl")
include("./models/islm.jl")
include("./models/adas.jl")
include("./models/new_keynesian.jl")
include("./models/var.jl")
include("./models/mundell_fleming.jl")
include("./models/keen.jl")
include("./models/sfc_sim.jl")
include("./models/capex_credit_cycle.jl")

# Cross-model result type (depends on RamseyModel and RBCModel)
include("./core/simulation_result.jl")
include("./core/compare.jl")

# モデル能力プロファイル・概念定義 metadata（#149 / Phase 5。全モデル型に依存。
# llm 層より前に定義し cross_model_reasoning.jl から参照できるようにする）
include("./core/model_capabilities.jl")

# 比較 API v2（#150 / Phase 5。日付・単位・概念対応・比較可能性を明示。
# model_capabilities.jl の概念定義 registry に依存。v1 compare.jl は非破壊）
include("./core/compare_v2.jl")

# Japan Fiscal Scenario Lab の capability / mapping contract（Issue #274 / Phase 3）。
# 宣言のみ（scenario catalog・adapter・runner は後続 Issue）。
# scenarios/macro_events.jl の語彙定数（MACRO_EVENT_TARGET_CONCEPTS・
# MACRO_EVENT_MAGNITUDE_SOURCES）と to_dict/to_json 規約に依存するため、
# core/model_capabilities.jl と同じ並びのここで include する。
include("./scenarios/japan_fiscal_capability.jl")

# #274 の capability findings を downstream（#275 の scenario schema・#276 の result
# artifact・Market Analyzer consumer）へ伝播する claim-level / coverage 契約
# （Issue #285）。japan_fiscal_capability.jl の registry・照会 API に依存するため、
# その直後に include する。
include("./scenarios/japan_fiscal_claim_contract.jl")

# DME real-rate model artifact（Issue #159 / economic-data-provider ADR 006 準拠。
# depends on NewKeynesianModel, json_io.jl, SHA）
include("./artifacts/json_canonical.jl")

# Japan Fiscal Scenario Lab: scenario catalog・explicit assumption schema・FRE context
# contract（Issue #275 / Phase 3）。japan_fiscal_capability.jl（#274）・
# japan_fiscal_claim_contract.jl（#285）の registry・照会 API と、
# artifacts/json_canonical.jl（sha256_hex_of_canonical）に依存するため、その直後に include する。
include("./scenarios/japan_fiscal_scenario_schema.jl")

include("./artifacts/real_rate_model_artifact.jl")
include("./artifacts/real_rate_model_artifact_export.jl")

# Julia品質Export Contract v1（Issue #207 / software-quality-dashboard 連携。
# depends on canonical_json_bytes（json_canonical.jl）と _detect_git_commit_sha
# （real_rate_model_artifact_export.jl）。他のモデル層とは独立した CI/tooling メタデータ）
include("./quality/quality_export.jl")

# Pkg.test/Aqua.jl/JuliaFormatter.jl の実測結果を quality export の result へ組み立てる
# 純粋関数群（Issue #208）。Test.jl オブジェクトへの依存は test/ 側に限定する設計
# （quality_capture.jl 冒頭コメント参照）。depends on quality_export.jl（redact_secrets 等）
include("./quality/quality_capture.jl")

# Batch run bundle (Issue #252, ADR 0026): run identity/provenance and the run
# manifest, then the S3 artifact sink.  cli.jl stores their types in its run state,
# so they are included first; they refer to the CLI error types only inside
# function bodies.  artifact_sink.jl is the only AWS-specific code in DME, and no
# model/domain code depends on either file.
include("./batch/run_manifest.jl")
include("./batch/artifact_sink.jl")

# Stable non-interactive CLI for orchestrators.  It is included after the quality
# export API because `dme quality-export` delegates persistence to that API.
include("./cli.jl")

# SFC 会計プリミティブ（会計表現をモデル方程式から分離。depends on SimulationResult）
include("./sfc/types.jl")
include("./sfc/serialization.jl")

# SFC 会計恒等式の検証エンジン（depends on sfc/types.jl。読み取り専用）
include("./analysis/sfc_accounting.jl")

# SIM 型 SFC モデルの adapter（depends on SIMModel・sfc/types.jl・sfc_accounting.jl。
# 水準系列 → SFCResult 構成 + 会計検証）
include("./analysis/sfc_sim_adapter.jl")

# 金融ストレス観測から導出する差分・変化指標（depends on
# data/financial_stress_provider.jl の FinancialStressSeries/FinancialStressRawDataset。
# CCC・SFCのいずれにも依存しない、Issue #260 Part B）
include("./analysis/financial_stress_diagnostics.jl")

# 2026-09 financial-instability live holdoutの構造化診断（depends on
# analysis/financial_stress_diagnostics.jl。CCC・Keenのモデル実行には依存しない
# （model_amplification_state・minsky_diagnostic_stateは静的citation）、Issue #260 Part D）
include("./analysis/financial_instability_holdout.jl")

# pre/post-FOMC financial-instability holdout比較 + finance-checker handoff artifact
# （depends on analysis/financial_instability_holdout.jl の assessment dict契約のみ。新規の
# EDP/FRED fetchを行わない読み取り専用層、Issue #271 Part C・Part D）
include("./analysis/financial_instability_comparison.jl")

# 部門別CAPEX・信用循環モデルの会計層（depends on CapexCreditCycleModel・sfc/types.jl・
# sfc_accounting.jl。会計表構築 + 会計恒等式検証 12 項目。`SFCResult` は返さない）
include("./analysis/capex_credit_cycle_accounting.jl")

# 部門別CAPEX・信用循環モデルのシナリオ層（Issue #182 / `I-4`。depends on CapexCreditCycleModel
# のみ。Sc0–Sc4 の定義と外生パス合成。イベント実行層（Phase 2）との接続点は
# `capex_exogenous_paths` が返す `Dict{Symbol,Vector{Float64}}` の1点に限定する）
include("./analysis/capex_credit_cycle_scenarios.jl")

# 部門別CAPEX・信用循環モデルの診断層（Issue #183 / `I-5`。depends on CapexCreditCycleModel・
# capex_credit_cycle_accounting.jl（会計違反の併記）・capex_credit_cycle_scenarios.jl
# （delayed_containment の延長再実行）。診断ラベル・funding_pressure_s・ループ利得・非線形性近傍・
# 反実仮想。読み取り専用でモデル本体の動学に影響しない）
include("./analysis/capex_credit_cycle_diagnostics.jl")

# 部門別CAPEX・信用循環モデルの実証較正層（Issue #244 / `P-4`。depends on
# CapexCreditCycleModel（capex_credit_cycle_model の structural 引数・CapexSteadyStateReport）・
# data/capex_credit_cycle_measurements.jl（CapexEmpiricalDataset・四半期ラベル parse）・
# artifacts/json_canonical.jl（sha256_hex_of_canonical）・JSON.jl。observation dataset の
# baseline 期間平均から 48 定常水準ターゲットと逆較正モデルを決定論的に構築する読み取り専用層）
include("./analysis/capex_credit_cycle_calibration.jl")

# 部門別CAPEX・信用循環モデルの実証識別層（Issue #245 / `P-5`。depends on
# analysis/capex_credit_cycle_calibration.jl（CapexEmpiricalCalibration・capex_parameter_class）・
# data/capex_credit_cycle_measurements.jl（CapexEmpiricalDataset）・models/capex_credit_cycle.jl
# （CAPEX_CC_PARAMETER_NAMES）・artifacts/json_canonical.jl（sha256_hex_of_canonical）・JSON.jl。
# EB-1–EB-7 の推定ブロック仕様と、観測 dataset からの推定可否・弱識別 W1–W4 の決定論的診断を
# 提供する読み取り専用層。パラメータ値の最適化は #246 / P-6 の責務）
include("./analysis/capex_credit_cycle_identification.jl")

# 部門別CAPEX・信用循環モデルの実証推定層（Issue #246 / P-6。depends on
# analysis/capex_credit_cycle_identification.jl（CapexEstimationBlockSpec・診断・_ccc_id_resolve）・
# analysis/capex_credit_cycle_calibration.jl（CapexEmpiricalCalibration・capex_parameter_class）・
# models/capex_credit_cycle.jl（_ccc_default_behavioral・CAPEX_CC_EST_PARAM_BOUNDS 対象・_CCC_S15）・
# analysis/keen_calibration.jl（_nelder_mead）・artifacts/json_canonical.jl（sha256_hex_of_canonical）。
# EB-1–EB-7 を 1 ブロックずつ限定推定し、弱識別を W1–W4 契約どおり降格させ、由来別 parameter
# artifact を生成する読み取り専用層。残差関数は #169 の式 ID と 1:1）
include("./analysis/capex_credit_cycle_estimation.jl")

# 部門別CAPEX・信用循環モデルの履歴再生候補選定層（Issue #247 / `P-7`。depends on
# data/capex_credit_cycle_measurements.jl（CapexEmpiricalDataset）・
# analysis/capex_credit_cycle_diagnostics.jl（CapexDiagnosticThresholds。NC-2の深さ閾値を
# 診断層と共有する）・scenarios/macro_events.jl（4層型）・scenarios/scenario_time.jl
# （CalendarQuarter）。`H1`–`H6` を `NC-1`–`NC-7` で機械的に評価し `selected` / `excluded` /
# `insufficient_data` を固定する読み取り専用層。replay の実行（capex_run 呼び出し）は行わない
# （`P-8` / #248 の責務）。`_scenario_sha256`・`_scenario_assumption_hash_dict`
# （scenarios/scenario_provenance.jl）は関数本体からのみ参照するため include 順序は問わない）
include("./analysis/capex_credit_cycle_history.jl")

# 部門別CAPEX・信用循環モデルの履歴再生実行層（Issue #248 / `P-8`。depends on
# analysis/capex_credit_cycle_history.jl（`CapexHistoricalEpisodeSpec`・私的ヘルパ群を再利用）・
# analysis/capex_credit_cycle_estimation.jl（`CapexParameterSet`・`CAPEX_CC_PARAMETER_SET_KINDS`）・
# analysis/capex_credit_cycle_calibration.jl（`CapexEmpiricalCalibration`。`capex_replay_model`
# のみが参照する）・models/capex_credit_cycle.jl（`capex_credit_cycle_model`・
# `_ccc_baseline_exog`・`capex_run`・`to_simulation_result`）・core/solver_options.jl
# （`CapexCreditCycleOptions`）・analysis/capex_credit_cycle_accounting.jl・
# analysis/capex_credit_cycle_diagnostics.jl・core/simulation_result.jl（いずれも前段で
# include 済み）。`scenarios/adapters/capex_credit_cycle_event_adapter.jl`（`map_event`）・
# `scenarios/scenario_provenance.jl`（`event_set_hash`・`_scenario_sha256`・
# `_scenario_hash_encode`）は本ファイルより後に include されるが、関数本体からの参照のみ
# のため include 順序は問わない（history.jl と同じ規約、本ファイル冒頭コメント参照）。
# `run_scenario`（scenario_runner.jl）は変更・呼び出しのいずれも行わない、独立した実証層）
include("./analysis/capex_credit_cycle_historical_replay.jl")

# 部門別 CAPEX・信用循環モデルの履歴再生検証層（Issue #249 / `P-9`。depends on
# analysis/capex_credit_cycle_historical_replay.jl（CapexHistoricalReplayRun）・
# data/capex_credit_cycle_measurements.jl（CapexEmpiricalDataset / evidence tier）・
# analysis/capex_credit_cycle_diagnostics.jl（credit-off 反実仮想）・
# analysis/scenario_diagnostics.jl（転換点・onset・持続期間の共有純関数。後段 include だが
# 関数本体から呼ぶため module 読み込み後に解決される）。数値 fit・動学・構造を単一 score / gate
# へ潰さない読み取り専用層であり、モデル動学・ScenarioRun API は変更しない。
include("./analysis/capex_credit_cycle_empirical_validation.jl")

# 部門別CAPEX・信用循環モデルのイベント mapping adapter（Issue #201 / `E-5`。depends on
# CapexCreditCycleModel・scenarios/macro_events.jl・scenario_time.jl・scenario_types.jl・
# analysis/capex_credit_cycle_scenarios.jl（`CapexShockSpec`・`capex_scenario`・
# `_ccc_persistence_spec`）。ScenarioAssumption（L3）→ AppliedModelInput（L4）変換と
# capex_scenario_assumptions（Sc0–Sc4 の L3 表現）を提供する）
include("./scenarios/adapters/capex_credit_cycle_event_adapter.jl")

# イベント・シナリオ実行層の再現契約・監査 dict・manifest 構築（Issue #203 / `E-7`。depends
# on artifacts/json_canonical.jl（canonical_json_bytes）・scenarios/scenario_types.jl
# （ScenarioProvenance）のみ。`ScenarioRun` 型へは依存しない。`event_set_hash`・
# `scenario_content_hash`・`params_hash`・`initial_state_id`・`solver_settings_hash`・
# `scenario_event_log`・型写像 encoder（`_scenario_hash_encode`）を提供する）
include("./scenarios/scenario_provenance.jl")

# イベント・シナリオ実行層の実行 API（Issue #202 / `E-6`。depends on CapexCreditCycleModel・
# scenarios/macro_events.jl・scenario_time.jl・scenario_types.jl・event_scheduler.jl・
# scenarios/adapters/capex_credit_cycle_event_adapter.jl（map_event）・
# analysis/capex_credit_cycle_accounting.jl（validate_capex_accounting）・
# analysis/capex_credit_cycle_diagnostics.jl（capex_diagnostics）・core/simulation_result.jl
# （to_simulation_result）・scenarios/scenario_provenance.jl（再現契約 hash）。
# Scenario → SimulationResult までを決定的な順序で実行する run_scenario を提供する)
include("./scenarios/scenario_runner.jl")

# イベント・シナリオ実行層の JSON シリアライズ・成果物保存・replay（Issue #203 / `E-7`。
# depends on scenarios/scenario_provenance.jl（hash・型写像 encoder）・
# scenarios/scenario_runner.jl（ScenarioRun・run_scenario）・artifacts/json_canonical.jl。
# `scenario_to_dict`/`scenario_from_dict`・`save_scenario_artifact`・`load_scenario`・
# `replay_scenario` を提供する)
include("./scenarios/scenario_serialization.jl")

# PNE sector-output-path の受理（X1）・cross-model mapping artifact と target profile・互換性判定
# と mapping 適用（X2/X3）（Issue #281 / `PN-1`。設計 docs/architecture/
# pne_sector_output_integration.md・ADR 0024）。depends on artifacts/json_canonical.jl
# （sha256_hex_of_canonical）・scenarios/scenario_time.jl（CalendarQuarter・quarter_of・
# quarter_label）・scenarios/scenario_serialization.jl（_scenario_json_to_plain）・JSON.jl・SHA。
# モデル・イベント層・run_scenario には依存しない（モデルへの適用は #282）。
include("./scenarios/pne_sector_output_path.jl")
include("./scenarios/cross_model_mapping.jl")
include("./scenarios/cross_model_compatibility.jl")

# 上流モデル由来入力（X4）・CCC cross-model adapter（X5）・cross-model 実行と保存/replay
# （X6/X7）（Issue #282 / `PN-2`）。depends on 上記 #281 の 3 ファイル・
# scenarios/scenario_runner.jl（Scenario 検証・map_event 適用・警告・metadata の内部関数）・
# scenarios/scenario_provenance.jl・scenarios/scenario_serialization.jl・models/capex_credit_cycle.jl
# （CAPEX_CC_EXOGENOUS_VARIABLES・_ccc_baseline_exog・capex_run）。run_scenario・map_event・
# Scenario・AppliedModelInput は変更しない。
include("./scenarios/cross_model_input.jl")
include("./scenarios/adapters/capex_credit_cycle_cross_model_adapter.jl")
include("./scenarios/cross_model_runner.jl")

# シナリオ比較診断（Issue #204 / `E-8`。depends on scenarios/scenario_types.jl・
# scenarios/scenario_runner.jl（ScenarioRun・run_scenario・ScenarioRunOptions）・
# scenarios/macro_events.jl（ScenarioAssumption・EventTiming）・core/simulation_result.jl
# （SimulationResult）・analysis/capex_credit_cycle_diagnostics.jl（CapexDiagnostics・
# CAPEX_CC_LOOP_IDS を任意引数としてのみ参照。capex_diagnostics 自体は変更しない）。
# `scenario_comparison`・`scenario_timing_sensitivity`・`scenario_magnitude_sensitivity` を
# 提供する読み取り専用層)
include("./analysis/scenario_diagnostics.jl")

# CCC: 実証robustness/sensitivity層（src/analysis/capex_credit_cycle_empirical_sensitivity.jl、
# Issue #250 / `P-10`。depends on capex_credit_cycle_historical_replay.jl・
# capex_credit_cycle_empirical_validation.jl・capex_credit_cycle_history.jl・
# capex_credit_cycle_estimation.jl・capex_credit_cycle_diagnostics.jl（capex_label_sensitivity）・
# scenario_diagnostics.jl（_scenario_shift_event_timing・_scenario_rebuild_assumption。いずれも
# 直前で include 済み）・data/capex_credit_cycle_measurements.jl・models/capex_credit_cycle.jl・
# scenarios/scenario_time.jl（すべて前段で include 済み）)
include("./analysis/capex_credit_cycle_empirical_sensitivity.jl")

# CCC: 実証統合デモ・artifact/report層（src/analysis/capex_credit_cycle_empirical_artifact.jl、
# Issue #251 / `P-11`。depends on data/capex_credit_cycle_catalog.jl（capex_series_catalog_to_dict）・
# data/capex_credit_cycle_provider.jl（CapexRawDataset）・data/capex_credit_cycle_measurements.jl
# （CapexEmpiricalDataset）・capex_credit_cycle_calibration.jl（capex_calibration_to_dict）・
# capex_credit_cycle_identification.jl（capex_identification_to_dict）・
# capex_credit_cycle_estimation.jl（capex_parameter_set_to_dict）・capex_credit_cycle_history.jl
# （capex_episode_spec_to_dict・capex_episode_assessment_to_dict）・
# capex_credit_cycle_historical_replay.jl（capex_historical_replay_run_to_dict・
# _capex_replay_json_num）・capex_credit_cycle_empirical_validation.jl
# （capex_empirical_validation_report_to_dict・_capex_validation_json_value）・
# capex_credit_cycle_empirical_sensitivity.jl（capex_empirical_sensitivity_report_to_dict。
# いずれも前段で include 済み）・artifacts/json_canonical.jl（canonical_json_bytes）)
include("./analysis/capex_credit_cycle_empirical_artifact.jl")

# Minsky financing regime diagnostics (depends on KeenModel and SimulationResult)
include("./analysis/minsky_regimes.jl")

# Minsky continuous diagnostics & summary (depends on minsky_regimes.jl)
include("./analysis/minsky_diagnostics.jl")

# Keen 限定キャリブレーション（depends on KeenModel と KeenEmpiricalDataset）
include("./analysis/keen_calibration.jl")

# Keen 実証バリデーション・感応度分析（depends on keen_calibration.jl と minsky_diagnostics.jl）
include("./analysis/keen_validation.jl")

# Visualization (depends on SimulationResult)
include("./core/visualization.jl")

# Minsky visualization (depends on minsky_diagnostics.jl and Plots)
include("./analysis/minsky_visualization.jl")

# Keen 実証比較可視化（depends on keen_validation.jl と minsky_visualization.jl）
include("./analysis/keen_empirical_visualization.jl")

# 部門別CAPEX・信用循環モデルの可視化（Issue #185 / `I-7`。depends on capex_credit_cycle.jl・
# capex_credit_cycle_diagnostics.jl・core/visualization.jl の `_categorical_bands`）
include("./analysis/capex_credit_cycle_visualization.jl")

# Keen 実証コンテキスト（depends on keen_validation.jl と minsky_diagnostics.jl。
# AnalysisContext の optional field 型を提供するため analysis_context.jl より前に include）
include("./llm/keen_empirical_context.jl")

# LLM context layer (depends on SimulationResult, model interface, keen_empirical_context.jl)
include("./llm/analysis_context.jl")
include("./llm/doc_context.jl")
include("./llm/prompts.jl")
include("./llm/provider.jl")

# Keen 実証結果の根拠付き説明 API・専用 prompt（depends on keen_empirical_context.jl,
# prompts.jl の _DISCLAIMER_JA, provider.jl の complete_from_prompt）
include("./llm/keen_empirical_prompts.jl")

# クロスモデル推論層（#132 / ADR 0006。depends on keen_empirical_context.jl の EvidenceSource 等,
# keen_empirical_prompts.jl の EvidenceClaim/ExplanationSection/_KEEN_SEVERITY_RANK/_keen_fmt,
# analysis_context.jl の ModelMetadata, provider.jl の complete_from_prompt）
include("./llm/cross_model_reasoning.jl")

# Keen–SFC 概念対応・非対応と比較レポート層（#151 / Phase 5。depends on
# core/model_capabilities.jl（能力・概念定義 metadata）, core/compare_v2.jl（比較可能性判定）,
# analysis/sfc_accounting.jl（会計 check）, llm/cross_model_reasoning.jl（ADR 0006 の型・context））
include("./analysis/keen_sfc_comparison.jl")

# Japan Fiscal Scenario Lab: model-specific adapter層（Issue #276。depends on
# scenarios/japan_fiscal_capability.jl（JapanFiscalModelMapping等、#274）・
# scenarios/japan_fiscal_scenario_schema.jl（JapanFiscalScenario、#275）・
# scenarios/scenario_time.jl（shock_shape_path・PersistenceSpec）・models/*.jl（全11モデル）。
# 一般macro-eventレイヤー（Scenario/run_scenario/map_event）は経由しない（ADR 0023）。
# 9モデル分の adapter 関数と JAPAN_FISCAL_MODEL_ADAPTERS registry を提供する)
include("./scenarios/adapters/japan_fiscal_model_adapters.jl")

# Japan Fiscal Scenario Lab: scenario runner・result artifact（Issue #276。depends on
# scenarios/adapters/japan_fiscal_model_adapters.jl（JAPAN_FISCAL_MODEL_ADAPTERS）・
# scenarios/japan_fiscal_claim_contract.jl（japan_fiscal_coverage・japan_fiscal_validate_claims、
# #285）・analysis/scenario_diagnostics.jl（_scenario_diag_* 診断プリミティブ）・
# artifacts/json_canonical.jl（canonical_json_bytes・sha256_hex_of_canonical）。
# `japan_fiscal_run`・`JapanFiscalScenarioResult`/`JapanFiscalScenarioRejection`・
# serialization・atomic save を提供する)
include("./scenarios/japan_fiscal_result.jl")

# Japan Fiscal Scenario Lab: deterministic E2E・Market Analyzer handoff bundle・replay
# （Issue #277。depends on scenarios/japan_fiscal_result.jl（japan_fiscal_run・
# japan_fiscal_artifact_from_dict）・scenarios/japan_fiscal_scenario_schema.jl（scenario decode・
# catalog / schema contract export）・scenarios/japan_fiscal_claim_contract.jl（downstream contract）・
# artifacts/json_canonical.jl（canonical_json_bytes）。versioned consumer bundle の生成・
# fail closed load・replay を提供する)
include("./scenarios/japan_fiscal_handoff.jl")

# Japan Fiscal Scenario Lab: fiscal-regime-engine の current acceptance artifact から observed context を
# 作る reader（Issue #316。depends on scenarios/japan_fiscal_scenario_schema.jl（JapanFiscalFREContext）・
# artifacts/json_io.jl・SHA。FRE の semantic_digest を再計算して snapshot_id を
# `fre-snapshot:sha256:<semantic_digest>` にする）
include("./scenarios/japan_fiscal_fre_acceptance.jl")

# Japan Fiscal Scenario Lab: scenario set 文書（Issue #317。depends on
# scenarios/japan_fiscal_scenario_schema.jl（scenario・assumption の decode）・
# scenarios/japan_fiscal_result.jl（japan_fiscal_preflight）・scenarios/japan_fiscal_handoff.jl
# （JapanFiscalHandoffCase・契約 version）。PAP が pin する検証レポートを作る）
include("./scenarios/japan_fiscal_scenario_set.jl")

# `dme japan-fiscal`（Issue #316・#317。depends on cli.jl（_dme_execute_run・exit code）・
# batch/artifact_sink.jl（input store の S3 GET）・上の Japan fiscal 一式。FRE acceptance artifact と
# scenario set を受け取り、handoff bundle を run manifest とともに publish する）
include("./batch/japan_fiscal_command.jl")

end
