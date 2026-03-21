package model

type WeatherResponse struct {
	// Current/Hourly/Daily are optional because callers can request partial slices.
	Lon     float64  `json:"lon"`
	Lat     float64  `json:"lat"`
	Current *Current `json:"current,omitempty"`
	Hourly  []Hourly `json:"hourly,omitempty"`
	Daily   []Daily  `json:"daily,omitempty"`
}

type Weather struct {
	ID          int    `json:"id"`
	Main        string `json:"main"`
	Description string `json:"description"`
	Icon        string `json:"icon"`
}

type OneHourRain struct {
	// OpenWeather uses numeric keys ("1h"), so field name cannot mirror JSON key.
	OneHour float64 `json:"1h"`
}

type FeelsLike struct {
	Day   float64 `json:"day"`
	Night float64 `json:"night"`
	Eve   float64 `json:"eve"`
	Morn  float64 `json:"morn"`
}

type Temp struct {
	Day   float64 `json:"day"`
	Night float64 `json:"night"`
	Eve   float64 `json:"eve"`
	Morn  float64 `json:"morn"`
	Min   float64 `json:"min"`
	Max   float64 `json:"max"`
}

type Current struct {
	// Dt/Sunrise/Sunset follow OpenWeather's Unix-seconds convention.
	Dt        int64     `json:"dt"`
	Temp      float64   `json:"temp"`
	FeelsLike float64   `json:"feels_like"`
	TempMin   float64   `json:"temp_min"`
	TempMax   float64   `json:"temp_max"`
	Pressure  int       `json:"pressure"`
	Humidity  int       `json:"humidity"`
	Uvi       float64   `json:"uvi"`
	Weather   []Weather `json:"weather"`
	WindSpeed float64   `json:"wind_speed"`
	WindDeg   int       `json:"wind_deg"`
	Sunrise   int64     `json:"sunrise"`
	Sunset    int64     `json:"sunset"`
	Clouds    int       `json:"clouds"`
	// Rain unmarshals to zero values when omitted by upstream, which the app
	// treats the same as no rainfall.
	Rain OneHourRain `json:"rain"`
}

type Hourly struct {
	// Dt follows OpenWeather's Unix-seconds convention.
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

type Daily struct {
	// Dt/Sunrise/Sunset follow OpenWeather's Unix-seconds convention.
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
