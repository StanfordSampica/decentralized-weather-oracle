;; Data Aggregator Contract
;; A distributed weather data oracle that collects, validates, and stores weather data

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-data (err u101))
(define-constant err-source-not-found (err u102))
(define-constant err-data-not-found (err u103))
(define-constant err-source-exists (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-invalid-temperature (err u106))
(define-constant err-invalid-humidity (err u107))
(define-constant err-invalid-pressure (err u108))

;; Data Variables
(define-data-var data-point-counter uint u0)
(define-data-var source-counter uint u0)
(define-data-var min-sources-required uint u3)
(define-data-var max-deviation-allowed uint u10)

;; Data Maps
(define-map weather-data-sources
  { source-id: uint }
  {
    source-name: (string-ascii 50),
    source-address: principal,
    is-active: bool,
    reliability-score: uint,
    total-submissions: uint
  }
)

(define-map weather-data-points
  { data-id: uint }
  {
    temperature: int,
    humidity: uint,
    pressure: uint,
    wind-speed: uint,
    precipitation: uint,
    location-lat: int,
    location-lon: int,
    timestamp: uint,
    source-id: uint,
    is-validated: bool,
    validator-count: uint
  }
)

(define-map aggregated-data
  { timestamp: uint, location-lat: int, location-lon: int }
  {
    avg-temperature: int,
    avg-humidity: uint,
    avg-pressure: uint,
    avg-wind-speed: uint,
    avg-precipitation: uint,
    data-quality-score: uint,
    source-count: uint
  }
)

(define-map historical-records
  { record-id: uint }
  {
    date: uint,
    location-lat: int,
    location-lon: int,
    temperature: int,
    humidity: uint,
    pressure: uint,
    wind-speed: uint,
    precipitation: uint
  }
)

(define-map data-validations
  { data-id: uint, validator: principal }
  { validated-at: uint, is-valid: bool }
)

;; Authorization map for data sources
(define-map authorized-sources
  { source-address: principal }
  { authorized: bool }
)

;; Public Functions

;; Register a new data source
(define-public (register-data-source (source-name (string-ascii 50)))
  (let
    (
      (source-id (+ (var-get source-counter) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-sources { source-address: tx-sender })) err-source-exists)
    
    (map-set weather-data-sources
      { source-id: source-id }
      {
        source-name: source-name,
        source-address: tx-sender,
        is-active: true,
        reliability-score: u100,
        total-submissions: u0
      }
    )
    
    (map-set authorized-sources
      { source-address: tx-sender }
      { authorized: true }
    )
    
    (var-set source-counter source-id)
    (ok source-id)
  )
)

;; Authorize a data source
(define-public (authorize-source (source-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-sources
      { source-address: source-address }
      { authorized: true }
    )
    (ok true)
  )
)

;; Submit weather data
(define-public (submit-weather-data
    (temperature int)
    (humidity uint)
    (pressure uint)
    (wind-speed uint)
    (precipitation uint)
    (location-lat int)
    (location-lon int)
    (source-id uint)
  )
  (let
    (
      (data-id (+ (var-get data-point-counter) u1))
      (current-time stacks-block-height)
    )
    ;; Validate authorization
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    ;; Validate data ranges
    (asserts! (and (>= temperature -500) (<= temperature 600)) err-invalid-temperature)
    (asserts! (<= humidity u100) err-invalid-humidity)
    (asserts! (and (>= pressure u800) (<= pressure u1200)) err-invalid-pressure)
    
    ;; Store data point
    (map-set weather-data-points
      { data-id: data-id }
      {
        temperature: temperature,
        humidity: humidity,
        pressure: pressure,
        wind-speed: wind-speed,
        precipitation: precipitation,
        location-lat: location-lat,
        location-lon: location-lon,
        timestamp: current-time,
        source-id: source-id,
        is-validated: false,
        validator-count: u0
      }
    )
    
    ;; Update source submission count
    (match (map-get? weather-data-sources { source-id: source-id })
      source-data
        (map-set weather-data-sources
          { source-id: source-id }
          (merge source-data { total-submissions: (+ (get total-submissions source-data) u1) })
        )
      false
    )
    
    (var-set data-point-counter data-id)
    (ok data-id)
  )
)

;; Validate a data point
(define-public (validate-data-point (data-id uint) (is-valid bool))
  (let
    (
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (match (map-get? weather-data-points { data-id: data-id })
      data-point
        (begin
          (map-set data-validations
            { data-id: data-id, validator: tx-sender }
            { validated-at: current-time, is-valid: is-valid }
          )
          
          (map-set weather-data-points
            { data-id: data-id }
            (merge data-point 
              { 
                validator-count: (+ (get validator-count data-point) u1),
                is-validated: (>= (+ (get validator-count data-point) u1) (var-get min-sources-required))
              }
            )
          )
          (ok true)
        )
      err-data-not-found
    )
  )
)

;; Store aggregated data
(define-public (store-aggregated-data
    (timestamp uint)
    (location-lat int)
    (location-lon int)
    (avg-temperature int)
    (avg-humidity uint)
    (avg-pressure uint)
    (avg-wind-speed uint)
    (avg-precipitation uint)
    (quality-score uint)
    (source-count uint)
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set aggregated-data
      { timestamp: timestamp, location-lat: location-lat, location-lon: location-lon }
      {
        avg-temperature: avg-temperature,
        avg-humidity: avg-humidity,
        avg-pressure: avg-pressure,
        avg-wind-speed: avg-wind-speed,
        avg-precipitation: avg-precipitation,
        data-quality-score: quality-score,
        source-count: source-count
      }
    )
    (ok true)
  )
)

;; Store historical record
(define-public (add-historical-record
    (date uint)
    (location-lat int)
    (location-lon int)
    (temperature int)
    (humidity uint)
    (pressure uint)
    (wind-speed uint)
    (precipitation uint)
  )
  (let
    (
      (record-id (+ (var-get data-point-counter) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set historical-records
      { record-id: record-id }
      {
        date: date,
        location-lat: location-lat,
        location-lon: location-lon,
        temperature: temperature,
        humidity: humidity,
        pressure: pressure,
        wind-speed: wind-speed,
        precipitation: precipitation
      }
    )
    (ok record-id)
  )
)

;; Update source reliability score
(define-public (update-reliability-score (source-id uint) (new-score uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? weather-data-sources { source-id: source-id })
      source-data
        (begin
          (map-set weather-data-sources
            { source-id: source-id }
            (merge source-data { reliability-score: new-score })
          )
          (ok true)
        )
      err-source-not-found
    )
  )
)

;; Deactivate a data source
(define-public (deactivate-source (source-id uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (match (map-get? weather-data-sources { source-id: source-id })
      source-data
        (begin
          (map-set weather-data-sources
            { source-id: source-id }
            (merge source-data { is-active: false })
          )
          (ok true)
        )
      err-source-not-found
    )
  )
)

;; Read-only Functions

;; Check if address is authorized
(define-read-only (is-authorized (source-address principal))
  (default-to false
    (get authorized (map-get? authorized-sources { source-address: source-address }))
  )
)

;; Get weather data point
(define-read-only (get-weather-data (data-id uint))
  (map-get? weather-data-points { data-id: data-id })
)

;; Get data source information
(define-read-only (get-data-source (source-id uint))
  (map-get? weather-data-sources { source-id: source-id })
)

;; Get aggregated data
(define-read-only (get-aggregated-data (timestamp uint) (location-lat int) (location-lon int))
  (map-get? aggregated-data { timestamp: timestamp, location-lat: location-lat, location-lon: location-lon })
)

;; Get historical record
(define-read-only (get-historical-record (record-id uint))
  (map-get? historical-records { record-id: record-id })
)

;; Get validation status
(define-read-only (get-validation (data-id uint) (validator principal))
  (map-get? data-validations { data-id: data-id, validator: validator })
)

;; Get current data point counter
(define-read-only (get-data-point-count)
  (ok (var-get data-point-counter))
)

;; Get source counter
(define-read-only (get-source-count)
  (ok (var-get source-counter))
)

;; Get minimum sources required
(define-read-only (get-min-sources)
  (ok (var-get min-sources-required))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; title: data-aggregator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

