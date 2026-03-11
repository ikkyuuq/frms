#let make-venue(venue, publisher) = {
  box(venue)
  h(1fr)
  box(publisher)
  v(2pt)
  line(length: 100%)
  v(5pt)
}

#let template(
  title: [],
  authors: (),
  received_date: [],
  revised_date: [],
  accepted_date: [],
  published_date: [],
  doi: "",
  keywords: (),
  abstract: [],
  venue: image("sensors-logo.png", height: 1.2cm),
  venue-abbrv: [Sensors],
  venue-link: "https://www.mdpi.com/journal/sensors",
  publisher: image("mdpi.svg", height: 1.2cm),
  paper-type: [Article],
  articlenumber: "1",
  details: auto,
  body,
) = {
  // MDPI standard margins: 1.5cm top, 3.5cm bottom, 1.75cm left and right
  set page(
    paper: "a4",
    margin: (top: 1.5cm, bottom: 3.5cm, left: 1.75cm, right: 1.75cm),
    footer: {
      set text(8pt)
      v(1fr)
      line(length: 100%, stroke: 0.5pt)
      v(5pt)
      [#venue-abbrv *#published_date.year*, #published_date.day, #published_date.month, #articlenumber ]
      h(1fr)
      link("https://doi.org/" + doi)
      v(0.75cm)
    }
  )

  // Font settings - slightly bigger sizes starting from 9pt base with compact line height
  set text(9pt, font: "TeX Gyre Pagella")
  set par(leading: 1.02em, justify: true)
  set list(indent: 8pt)
  
  // Heading styles - scaled proportionally
  show heading.where(level: 1): set text(11pt, weight: "bold")
  show heading.where(level: 1): set block(below: 8pt, above: 12pt)
  show heading.where(level: 2): set text(9pt, weight: "bold")
  show heading.where(level: 2): set block(below: 6pt, above: 10pt)

  make-venue(venue, publisher)

  emph(paper-type)
  v(-4pt)
  strong({
    block(text(16pt, title))
    v(4pt)
    authors.enumerate().map(((i, author)) => author.name + [ ] + super[#{i+1}]).join(", ")
  })

  // Details format - scaled to 9pt base
  let details-content = [
    #set text(7pt)
    #set par(leading: 7pt)
    *Received:* #received_date.day #received_date.month #received_date.year

    *Revised:* #revised_date.day #revised_date.month #revised_date.year
    
    *Accepted:* #accepted_date.day #accepted_date.month #accepted_date.year
    
    *Published:* #published_date.day #published_date.month #published_date.year

    #v(12pt)

    *Citation:* #{authors.map(author => author.name).join("; ")}.
    #title.
    #venue-abbrv 
    *#published_date.year,* #articlenumber.
    #link("https://doi.org/" + doi)
    
    #v(12pt)
    
    *Copyright:* © #published_date.year by the authors.
    Licensee MDPI, Basel, Switzerland.
    This article is an open access article
    distributed under the terms and
    conditions of the Creative Commons
    Attribution (CC BY) license.
    (#link("https://creativecommons.org/licenses/by/4.0/")).
    
    #if details != auto {
      v(12pt)
      details
    }
  ]

  // Original grid layout with updated details
  show: (body) => grid(
    columns: (120pt, 1fr),
    column-gutter: 10pt,
    align(bottom, details-content),
    body,
  )

  v(12pt)

  // Authors affiliations - 9pt
  text(9pt)[
    #for (i, author) in authors.enumerate() [
      #grid(
        columns: (12pt, 1fr),
        column-gutter: 4pt,
        align(top, box(width: 12pt, super[#{i+1}])),
        par(spacing: 4pt)[#{author.department}; #{author.institution}; #{author.city}; #{author.country}; #link("mailto:" + author.mail)]
      )
    ]
  ]

  v(12pt)

  // Abstract section
  text(9pt)[
    #strong(text(10pt)[Abstract])
    
    #v(6pt)
    
    #abstract
    
    #v(8pt)
    
    #strong[Keywords:] #{keywords.join("; ")}
  ]

  v(5pt)
  line(length: 100%, stroke: 0.5pt)
  v(0pt)

  // Figure formatting
  show figure: align.with(center)
  show figure: set text(8pt)
  show figure.caption: pad.with(x: 10%)

  body
}
