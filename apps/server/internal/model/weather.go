package model

// WeatherResponse represents the OpenWeatherMap One Call API 3.0 response
// for a given geographic coordinate. It includes current conditions, an
// hourly forecast (48 hours), and a daily forecast (8 days).
type WeatherResponse struct {
	Lon     float64  `json:"lon"`
	Lat     float64  `json:"lat"`
	Current *Current `json:"current,omitempty"`
	Hourly  []Hourly `json:"hourly,omitempty"`
	Daily   []Daily  `json:"daily,omitempty"`
}

// Weather describes a single weather condition (e.g. "Rain", "Clouds")
// with its OpenWeatherMap icon code.
type Weather struct {
	ID          int    `json:"id"`
	Main        string `json:"main"`
	Description string `json:"description"`
	Icon        string `json:"icon"`
}

// OneHourRain holds the accumulated rain volume (mm) for the past hour.
type OneHourRain struct {
	OneHour float64 `json:"1h"`
}

// FeelsLike holds the perceived temperature (°C) for different times of day
// in a daily forecast entry.
type FeelsLike struct {
	Day   float64 `json:"day"`
	Night float64 `json:"night"`
	Eve   float64 `json:"eve"`
	Morn  float64 `json:"morn"`
}

// Temp holds the temperature (°C) breakdown for a daily forecast entry,
// including daytime, nighttime, morning, evening, minimum, and maximum values.
type Temp struct {
	Day   float64 `json:"day"`
	Night float64 `json:"night"`
	Eve   float64 `json:"eve"`
	Morn  float64 `json:"morn"`
	Min   float64 `json:"min"`
	Max   float64 `json:"max"`
}

// Current holds the current weather conditions for a location at the time
// of the API response.
type Current struct {
	Dt        int64       `json:"dt"`
	Temp      float64     `json:"temp"`
	FeelsLike float64     `json:"feels_like"`
	TempMin   float64     `json:"temp_min"`
	TempMax   float64     `json:"temp_max"`
	Pressure  int         `json:"pressure"`
	Humidity  int         `json:"humidity"`
	Uvi       float64     `json:"uvi"`
	Weather   []Weather   `json:"weather"`
	WindSpeed float64     `json:"wind_speed"`
	WindDeg   int         `json:"wind_deg"`
	Sunrise   int64       `json:"sunrise"`
	Sunset    int64       `json:"sunset"`
	Clouds    int         `json:"clouds"`
	Rain      OneHourRain `json:"rain"`
}

// Hourly holds a single hour's forecast data from the 48-hour forecast.
type Hourly struct {
	Dt                         int64       `json:"dt"`
	Temp                       float64     `json:"temp"`
	TempMin                    float64     `json:"temp_min"`
	TempMax                    float64     `json:"temp_max"`
	FeelsLike                  float64     `json:"feels_like"`
	Pressure                   int         `json:"pressure"`
	Humidity                   int         `json:"humidity"`
	Uvi                        float64     `json:"uvi"`
	Weather                    []Weather   `json:"weather"`
	WindSpeed                  float64     `json:"wind_speed"`
	WindDeg                    int         `json:"wind_deg"`
	Clouds                     int         `json:"clouds"`
	Rain                       OneHourRain `json:"rain"`
	ProbabilityOfPrecipitation float64     `json:"pop"`
}

// Daily holds a single day's forecast data from the 8-day forecast,
// including sunrise/sunset times, temperature range, and precipitation.
type Daily struct {
	Dt                         int64     `json:"dt"`
	Sunrise                    int64     `json:"sunrise"`
	Sunset                     int64     `json:"sunset"`
	Clouds                     int       `json:"clouds"`
	Temp                       Temp      `json:"temp"`
	FeelsLike                  FeelsLike `json:"feels_like"`
	Pressure                   int       `json:"pressure"`
	Humidity                   int       `json:"humidity"`
	Uvi                        float64   `json:"uvi"`
	Visibility                 int       `json:"visibility"`
	WindSpeed                  float64   `json:"wind_speed"`
	WindDeg                    int       `json:"wind_deg"`
	Weather                    []Weather `json:"weather"`
	Rain                       float64   `json:"rain"`
	ProbabilityOfPrecipitation float64   `json:"pop"`
}
