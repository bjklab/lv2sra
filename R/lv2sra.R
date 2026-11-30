#' Prepare NCBI BioSample and SRA metadata from a biobank sample report
#'
#' Reorganizes a biobank sample report (e.g. `IDSampleByStudy_*.xlsx`) into
#' the two tables needed for an NCBI SRA submission:
#' \enumerate{
#'   \item BioSample attributes, laid out in the column order of an NCBI
#'     BioSample package template (Metagenome.environmental.1.0 or
#'     Microbe.1.0). The templates ship with the package as the zero-row data
#'     frames `Metagenome_environmental` and `Microbe`.
#'   \item SRA metadata, one row per sample, linking each sample to its two
#'     paired-end read files (R1 and R2). By default these are named
#'     `<Sample>_R1.fastq.gz` and `<Sample>_R2.fastq.gz`; if `fastq_dir` is
#'     given, the actual files are found by their "R1"/"R2" designator, e.g.
#'     `<Sample>_S294_R1_001.fastq.gz`.
#' }
#' Both tables share `sample_name` (the report's "Sample" column), which the
#' NCBI Submission Portal uses to join SRA runs to BioSamples.
#' If `fastq_dir` is given, a message reports the number and percentage of
#' `input_xlsx` samples found in `fastq_dir`, and of `fastq_dir` samples found
#' in `input_xlsx`.
#'
#' Samples whose "Sample Type" is a laboratory derivative (see
#' `derived_sample_types`, e.g. DNA, Cell Lysate or a bacterial isolate) are
#' described by the specimen they came from, taken from the "Original Sample
#' Type" column. That specimen type sets the organism, `isolation_source`, body
#' site and, for isolates, whether there is a host.
#'
#' @param input_xlsx Path to the sample report. Must contain the columns
#'   "Sample", "Sample Type" and "Collection Date". "External Participant ID",
#'   "Original Sample Type" and "Microbial Species" are used when present.
#' @param package BioSample package to target: `"metagenome"`
#'   (Metagenome.environmental.1.0) or `"microbe"` (Microbe.1.0).
#' @param output_dir Directory to write the outputs to (two .tsv files and one
#'   .xlsx with both tables). Created if needed. If `NULL`, nothing is written.
#' @param bioproject_accession BioProject accession (e.g. `"PRJNA123456"`).
#'   Leave blank if it is not yet assigned.
#' @param geo_loc_name Mandatory geographic location, using the INSDC country
#'   vocabulary, e.g. `"USA: Pennsylvania, Philadelphia"`.
#' @param lat_lon Latitude and longitude, e.g. `"39.95 N 75.19 W"`. Mandatory
#'   for the metagenome package; optional (left blank if `"missing"`) for the
#'   microbe package.
#' @param host Natural host organism, as a full taxonomic name. For the
#'   metagenome package, only applied to samples from a human metagenome
#'   (organism starting with "human"); left blank for environmental samples and
#'   blanks. For the microbe package, applied to every isolate except those
#'   cultured from `environmental_sample_types`.
#' @param metagenome_organism For the metagenome package: either a named
#'   character vector mapping specimen types to NCBI Taxonomy metagenome
#'   names, or a single string applied to every sample. Unmapped types get
#'   `"missing"` and a warning. The default covers the specimen types found in
#'   the MOTION LabVantage reports; every name is a valid NCBI Taxonomy name:
#'   \itemize{
#'     \item stool, feces, stool in glycerol/RNAlater, stool, rectal and
#'       perirectal swabs: "human gut metagenome"
#'     \item axilla and groin swabs: "human skin metagenome"
#'     \item nasal swabs: "human nasopharyngeal metagenome"
#'     \item oral and throat swabs: "human oral metagenome"; saliva:
#'       "human saliva metagenome"
#'     \item sputum: "human sputum metagenome"
#'     \item endotracheal aspirates and tracheostomy inner cannulas:
#'       "human tracheal metagenome"
#'     \item urine: "human urinary tract metagenome"
#'     \item serum, plasma and whole blood: "human blood metagenome"
#'     \item environmental, environment and fomite swabs: "indoor metagenome"
#'       (use "hospital metagenome" if all of them are from hospital surfaces)
#'     \item buffer (reagent blanks): "blank sample"
#'   }
#'   Bacterial cultures and isolates are left unmapped: they belong in the
#'   microbe package.
#' @param derived_sample_types "Sample Type" values that are laboratory
#'   derivatives rather than specimens, including cultured isolates ("Bacterial
#'   Cell Iso"). For these samples the "Original Sample Type" column is used
#'   instead, when it is filled in, so an isolate is described by the specimen
#'   it was cultured from.
#' @param microbe_organism For the microbe package: organism name applied to
#'   every sample (or a vector with one value per sample). If `NULL`, the
#'   report's "Microbial Species" column is used; samples with no organism get
#'   `"missing"` and a warning.
#' @param microbe_sample_type For the microbe package: value of the mandatory
#'   `sample_type` attribute, e.g. `"cell culture"` or `"mixed culture"`.
#' @param body_site Named character vector mapping specimen types to the
#'   body site written to `host_tissue_sampled` (microbe package only).
#' @param environmental_sample_types Specimen types from the built environment
#'   rather than a host. Isolates cultured from them get a blank `host`
#'   (microbe package only).
#' @param include_subject_id If `TRUE`, the report's "External Participant ID"
#'   is added as the custom BioSample attribute `host_subject_id`. The internal
#'   "Participant" ID is never exported.
#' @param fastq_dir Optional directory of FASTQ files. If given, read files are
#'   recognized by their "R1"/"R2" designator (e.g.
#'   `S_250917_01842_S294_R1_001.fastq.gz`) and matched to the "Sample" ID: the
#'   text before "_R1"/"_R2" must be the Sample ID, alone or followed by "_" and
#'   anything else (e.g. `_S294`), so sample `S-240926-01587` matches
#'   `S-240926-01587_S294_R1_001.fastq.gz` but sample `S-1` does not match
#'   `S-10_R1_001.fastq.gz`. Matching is case-sensitive and character-exact, so
#'   `-` and `_` are not interchangeable. The actual file names are used in
#'   `filename`/`filename2`. Samples whose R1 or R2 file is not found are dropped
#'   with a warning. If a sample matches more than one pair of files, one pair is
#'   used and a warning names the sample. A FASTQ sample is one unique file name
#'   stem (the text before "_R1"/"_R2"). Sample name matches are summarized in a
#'   console message (see Description); a sample with only one of its two read
#'   files still counts as found there, because its name matches, but is dropped
#'   from the output.
#' @param library_strategy SRA library strategy (e.g. `"WGS"`, `"AMPLICON"`).
#' @param library_source SRA library source. If `NULL`, `"METAGENOMIC"` for the
#'   metagenome package and `"GENOMIC"` for the microbe package.
#' @param library_selection SRA library selection method (e.g. `"RANDOM"`,
#'   `"PCR"`).
#' @param platform Sequencing platform (e.g. `"ILLUMINA"`).
#' @param instrument_model Sequencing instrument, using SRA's controlled
#'   vocabulary (e.g. `"Illumina NovaSeq 6000"`, `"Illumina NovaSeq X"`).
#' @param design_description Free-text description of library preparation.
#'   If `NULL`, a description is generated from the package and sample type,
#'   e.g. "Paired-end whole-genome sequencing of DNA extracted from an isolate
#'   cultured from throat swab". The SRA `title` is generated the same way:
#'   from the specimen type for metagenomes, and from the organism and Sample
#'   ID for isolates (e.g. "Whole-genome sequencing of Staphylococcus aureus
#'   isolate S_240926_02278").
#'
#' @return A list with two data frames: `biosample` (BioSample attributes, in
#'   template column order) and `sra` (SRA metadata, with `filename` and
#'   `filename2` for the R1 and R2 reads). Returned invisibly when
#'   `output_dir` is not `NULL`.
#'
#' @examples
#' \dontrun{
#' prepare_sra_metadata(
#'   "IDSampleByStudy_brendank_Oct-28-2026-06-43-49.xlsx",
#'   package = "metagenome",
#'   geo_loc_name = "USA: Pennsylvania, Philadelphia",
#'   lat_lon = "39.95 N 75.19 W"
#' )
#' }
#'
#' @importFrom readxl read_excel
#' @importFrom writexl write_xlsx
#' @export
prepare_sra_metadata <- function(input_xlsx,
                                 package = c("metagenome", "microbe"),
                                 output_dir = dirname(input_xlsx),
                                 bioproject_accession = "",
                                 geo_loc_name = "missing",
                                 lat_lon = "missing",
                                 host = "Homo sapiens",
                                 metagenome_organism = c(
                                   # Gut
                                   "Stool"                  = "human gut metagenome",
                                   "Feces"                  = "human gut metagenome",
                                   "Stool in Glycerol"      = "human gut metagenome",
                                   "Stool in RNALater"      = "human gut metagenome",
                                   "Stool Swab"             = "human gut metagenome",
                                   "Rectal Swab"            = "human gut metagenome",
                                   "Perirectal Swab"        = "human gut metagenome",
                                   # Skin
                                   "Axilla Swab"            = "human skin metagenome",
                                   "Groin Swab"             = "human skin metagenome",
                                   # Upper airway and mouth
                                   "Nasal Swab"             = "human nasopharyngeal metagenome",
                                   "Oral Swab"              = "human oral metagenome",
                                   "Throat Swab"            = "human oral metagenome",
                                   "Saliva"                 = "human saliva metagenome",
                                   # Lower airway
                                   "Sputum"                 = "human sputum metagenome",
                                   "EndotrachealAspirate"   = "human tracheal metagenome",
                                   "Inner Cannula"          = "human tracheal metagenome",
                                   # Urine and blood
                                   "Urine"                  = "human urinary tract metagenome",
                                   "Blood Serum"            = "human blood metagenome",
                                   "Plasma (EDTA)"          = "human blood metagenome",
                                   "Whole Blood"            = "human blood metagenome",
                                   "Whole Blood (EDTA)"     = "human blood metagenome",
                                   "Whole Blood (Heparin)"  = "human blood metagenome",
                                   # Built environment
                                   "Environmental Swab"     = "indoor metagenome",
                                   "Environment"            = "indoor metagenome",
                                   "Fomite Swab"            = "indoor metagenome",
                                   # Negative controls
                                   "Buffer"                 = "blank sample"
                                 ),
                                 derived_sample_types = c(
                                   "DNA", "RNA", "Cell Lysate", "Cell Pellet",
                                   "Cells", "Cell Suspension", "Fluid", "Virus",
                                   "Bacterial Cell Iso"
                                 ),
                                 microbe_organism = NULL,
                                 microbe_sample_type = "missing",
                                 body_site = c(
                                   "Stool"                  = "feces",
                                   "Feces"                  = "feces",
                                   "Stool in Glycerol"      = "feces",
                                   "Stool in RNALater"      = "feces",
                                   "Stool Swab"             = "feces",
                                   "Rectal Swab"            = "rectum",
                                   "Perirectal Swab"        = "perirectal region",
                                   "Axilla Swab"            = "axilla",
                                   "Groin Swab"             = "groin",
                                   "Nasal Swab"             = "anterior nares",
                                   "Oral Swab"              = "oral cavity",
                                   "Throat Swab"            = "oropharynx",
                                   "Saliva"                 = "oral cavity",
                                   "Sputum"                 = "lower respiratory tract",
                                   "EndotrachealAspirate"   = "trachea",
                                   "Inner Cannula"          = "trachea",
                                   "Urine"                  = "urinary tract",
                                   "Blood Serum"            = "blood",
                                   "Plasma (EDTA)"          = "blood",
                                   "Whole Blood"            = "blood",
                                   "Whole Blood (EDTA)"     = "blood",
                                   "Whole Blood (Heparin)"  = "blood"
                                 ),
                                 environmental_sample_types = c(
                                   "Environmental Swab", "Environment",
                                   "Fomite Swab"
                                 ),
                                 include_subject_id = TRUE,
                                 fastq_dir = NULL,
                                 library_strategy = "WGS",
                                 library_source = NULL,
                                 library_selection = "RANDOM",
                                 platform = "ILLUMINA",
                                 instrument_model = "Illumina NovaSeq 6000",
                                 design_description = NULL) {
  package <- match.arg(package)

  # ---- Template columns -------------------------------------------------------
  # The bundled templates are zero-row data frames whose column names give the
  # output columns and their order. Asterisks mark mandatory fields.
  template <- switch(package,
                     metagenome = lv2sra::Metagenome_environmental,
                     microbe    = lv2sra::Microbe)
  template_name <- switch(package,
                          metagenome = "Metagenome.environmental.1.0",
                          microbe    = "Microbe.1.0")
  template_cols <- names(template)

  # ---- Read and validate the sample report ----------------------------------
  report <- readxl::read_excel(input_xlsx)
  required <- c("Sample", "Sample Type", "Collection Date")
  missing_cols <- setdiff(required, names(report))
  if (length(missing_cols)) {
    stop("Input is missing required column(s): ",
         paste(missing_cols, collapse = ", "))
  }
  report <- report[!is.na(report$Sample) & nzchar(report$Sample), ]
  if (anyDuplicated(report$Sample)) {
    dups <- unique(report$Sample[duplicated(report$Sample)])
    stop("Duplicate Sample IDs in input: ", paste(utils::head(dups, 10), collapse = ", "))
  }

  # ---- Paired-end read files: <Sample>_R1.fastq.gz / <Sample>_R2.fastq.gz ---
  report$filename  <- paste0(report$Sample, "_R1.fastq.gz")
  report$filename2 <- paste0(report$Sample, "_R2.fastq.gz")

  if (!is.null(fastq_dir)) {
    # Discover read files by their R1/R2 designator, e.g.
    # S_250917_01842_S294_R1_001.fastq.gz (Illumina/bcl2fastq naming). A file
    # matches a sample when the text before "_R1"/"_R2" is the Sample ID, alone
    # or followed by "_" and anything else ("_S294", "_S572_L001"). The "_"
    # keeps sample S-1 from claiming the files of sample S-10.
    fq_files <- list.files(fastq_dir, pattern = "_R[12](_001)?\\.f(ast)?q(\\.gz)?$")
    fq_read  <- sub("^.*_R([12])(_001)?\\.f(ast)?q(\\.gz)?$", "\\1", fq_files)
    fq_stem  <- sub("_R[12](_001)?\\.f(ast)?q(\\.gz)?$", "", fq_files)
    fq_samples <- unique(fq_stem)
    samples <- as.character(report$Sample)

    # Assign each stem to its longest matching Sample ID, so that S_1_2_S5
    # belongs to sample S_1_2 even if the report also has a sample S_1.
    stem_sample <- vapply(fq_samples, function(stem) {
      hits <- samples[stem == samples | startsWith(stem, paste0(samples, "_"))]
      if (length(hits)) hits[which.max(nchar(hits))] else NA_character_
    }, character(1), USE.NAMES = FALSE)

    stem_reads <- function(read) {
      idx <- fq_read == read
      fq_files[idx][match(fq_samples, fq_stem[idx])]
    }
    stem_r1 <- stem_reads("1")
    stem_r2 <- stem_reads("2")

    # Take R1 and R2 from the same stem, preferring a complete pair and then the
    # shortest stem (an exact match to the Sample ID comes first).
    stem_complete <- !is.na(stem_r1) & !is.na(stem_r2)
    stem_order <- order(!stem_complete, nchar(fq_samples))
    chosen <- stem_order[match(samples, stem_sample[stem_order])]
    r1 <- stem_r1[chosen]
    r2 <- stem_r2[chosen]

    paired <- stem_sample[stem_complete & !is.na(stem_sample)]
    multi <- unique(paired[duplicated(paired)])
    if (length(multi)) {
      warning(length(multi), " sample(s) match more than one pair of FASTQ ",
              "files in ", fastq_dir, "; only one pair was used for each: ",
              paste(utils::head(multi, 10), collapse = ", "),
              if (length(multi) > 10) ", ..." else "", call. = FALSE)
    }

    has_r1 <- !is.na(r1)
    has_r2 <- !is.na(r2)
    report$filename[has_r1]  <- r1[has_r1]
    report$filename2[has_r2] <- r2[has_r2]

    # Report how well the sample names overlap, using the matches found above.
    xlsx_found <- samples %in% stem_sample
    fq_found <- !is.na(stem_sample)
    count_pct <- function(found) {
      sprintf("%d of %d (%.1f%%)", sum(found), length(found),
              if (length(found)) 100 * mean(found) else 0)
    }
    message("Sample name matches between input_xlsx and fastq_dir:\n",
            "  input_xlsx samples found in fastq_dir: ", count_pct(xlsx_found), "\n",
            "  fastq_dir samples found in input_xlsx: ", count_pct(fq_found))

    incomplete <- !(has_r1 & has_r2)
    if (any(incomplete)) {
      warning(sum(incomplete), " sample(s) lack an R1 and/or R2 file in ",
              fastq_dir, " and were dropped: ",
              paste(utils::head(report$Sample[incomplete], 10), collapse = ", "),
              if (sum(incomplete) > 10) ", ..." else "", call. = FALSE)
    }
    report <- report[!incomplete, ]
  }

  n <- nrow(report)

  if (n == 0) {
          stop("No samples remain after matching to FASTQ files",
              if (!is.null(fastq_dir)) paste0(" in '", fastq_dir, "'"),
              ". Check that Sample IDs match file names (e.g. '-' vs '_').",
              call. = FALSE)
      }

  # ---- Specimen type ---------------------------------------------------------
  # Derivatives (DNA, Cell Lysate, isolates, ...) are described by the specimen
  # they came from, recorded in "Original Sample Type".
  sample_type <- report$`Sample Type`
  if ("Original Sample Type" %in% names(report)) {
    original_type <- report$`Original Sample Type`
    use_original <- sample_type %in% derived_sample_types & !is.na(original_type)
    sample_type[use_original] <- original_type[use_original]
  }
  sample_type[is.na(sample_type) | !nzchar(sample_type)] <- "missing"

  # ---- Collection date -> ISO 8601 (YYYY-MM-DD) ------------------------------
  # The report stores Excel serial numbers; also handle dates and text.
  raw_date <- report$`Collection Date`
  if (inherits(raw_date, c("POSIXct", "Date"))) {
    collection_date <- as.Date(raw_date)
  } else {
    num_date <- suppressWarnings(as.numeric(raw_date))
    collection_date <- as.Date(num_date, origin = "1899-12-30")
    text_date <- is.na(num_date) & !is.na(raw_date)
    collection_date[text_date] <- as.Date(raw_date[text_date], optional = TRUE)
  }
  collection_date <- format(collection_date, "%Y-%m-%d")
  collection_date[is.na(collection_date)] <- "missing"

  subject_id <- if ("External Participant ID" %in% names(report)) {
    report$`External Participant ID`
  } else {
    rep(NA_character_, n)
  }
  title <- paste0(ifelse(is.na(subject_id), "", paste0(subject_id, " ")),
                  sample_type, " ", collection_date)

  # Look up sample types in a named vector, with a fallback for unmapped ones.
  lookup <- function(map, default) {
    out <- unname(map[sample_type])
    out[is.na(out)] <- default
    out
  }

  # ---- Package-specific attribute values -------------------------------------
  # Keys are harmonized attribute names (without the template's "*" marker).
  if (package == "metagenome") {
    organism <- if (length(metagenome_organism) == 1 && is.null(names(metagenome_organism))) {
      rep(metagenome_organism, n)
    } else {
      lookup(metagenome_organism, "missing")
    }
    unmapped <- organism == "missing"
    if (any(unmapped)) {
      counts <- table(sample_type[unmapped])
      warning(sum(unmapped), " sample(s) have a specimen type with no ",
              "metagenome organism mapping (organism set to 'missing'): ",
              paste0(names(counts), " (", counts, ")", collapse = ", "),
              ". Add them to `metagenome_organism`; bacterial cultures and ",
              "isolates belong in the microbe package.", call. = FALSE)
    }
    values <- list(
      sample_name          = report$Sample,
      sample_title         = title,
      bioproject_accession = bioproject_accession,
      organism             = organism,
      # Environmental samples and blanks have no host.
      host                 = ifelse(grepl("^human ", organism), host, ""),
      isolation_source     = sample_type,
      collection_date      = collection_date,
      geo_loc_name         = geo_loc_name,
      lat_lon              = lat_lon,
      samp_collect_device  = ifelse(grepl("swab", sample_type, ignore.case = TRUE),
                                    "swab", ""),
      source_material_id   = report$Sample
    )
    if (is.null(library_source)) library_source <- "METAGENOMIC"
  } else {
    organism <- if (!is.null(microbe_organism)) {
      rep(microbe_organism, length.out = n)
    } else if ("Microbial Species" %in% names(report)) {
      as.character(report$`Microbial Species`)
    } else {
      rep(NA_character_, n)
    }
    no_organism <- is.na(organism) | !nzchar(organism)
    if (any(no_organism)) {
      warning(sum(no_organism), " sample(s) have no organism (the 'Microbial ",
              "Species' column is empty). Supply `microbe_organism`; NCBI ",
              "requires a valid taxonomic name.", call. = FALSE)
      organism[no_organism] <- "missing"
    }
    values <- list(
      sample_name          = report$Sample,
      sample_title         = title,
      bioproject_accession = bioproject_accession,
      organism             = organism,
      isolate              = report$Sample,
      # Isolates cultured from the built environment have no host.
      host                 = ifelse(sample_type %in% environmental_sample_types,
                                    "", host),
      isolation_source     = sample_type,
      collection_date      = collection_date,
      geo_loc_name         = geo_loc_name,
      sample_type          = microbe_sample_type,
      host_tissue_sampled  = lookup(body_site, ""),
      lat_lon              = if (identical(lat_lon, "missing")) "" else lat_lon
    )
    if (is.null(library_source)) library_source <- "GENOMIC"
  }

  # ---- Assemble BioSample table in template column order ---------------------
  biosample <- as.data.frame(
    lapply(template_cols, function(col) {
      v <- values[[sub("^\\*", "", col)]]
      if (is.null(v)) v <- ""
      v <- rep_len(as.character(v), n)
      v[is.na(v)] <- ""
      v
    }),
    stringsAsFactors = FALSE, check.names = FALSE
  )
  names(biosample) <- template_cols

  # Custom attribute (NCBI allows extra columns after the template ones).
  if (include_subject_id && !all(is.na(subject_id))) {
    biosample$host_subject_id <- ifelse(is.na(subject_id), "", subject_id)
  }

  # NCBI rejects BioSamples whose attributes (other than name/title/
  # description) are identical; flag any so they can be distinguished.
  attr_cols <- setdiff(names(biosample),
                       c("*sample_name", "sample_title", "description"))
  dup_attrs <- duplicated(biosample[attr_cols]) |
    duplicated(biosample[attr_cols], fromLast = TRUE)
  if (any(dup_attrs)) {
    warning(sum(dup_attrs), " BioSamples share identical attributes and ",
            "will be rejected by NCBI; add a distinguishing attribute.",
            call. = FALSE)
  }

  # ---- SRA metadata table (one row per sample, R1 + R2 files) ---------------
  # Metagenomes are described by their specimen; isolates by their organism
  # and the specimen they were cultured from.
  specimen <- tolower(sample_type)
  if (package == "metagenome") {
    sra_title <- paste0("Shotgun metagenomic sequencing of ", specimen,
                        " (", report$Sample, ")")
    default_description <- paste("Paired-end shotgun metagenomic sequencing",
                                 "of DNA extracted from", specimen)
  } else {
    known_organism <- organism != "missing"
    sra_title <- paste0("Whole-genome sequencing of ",
                        ifelse(known_organism, paste0(organism, " "), ""),
                        "isolate ", report$Sample)
    default_description <- paste0(
      "Paired-end whole-genome sequencing of DNA extracted from an isolate",
      ifelse(sample_type != "missing", paste(" cultured from", specimen), "")
    )
  }
  if (is.null(design_description)) design_description <- default_description
  sra <- data.frame(
    sample_name        = report$Sample,
    library_ID         = report$Sample,
    title              = sra_title,
    library_strategy   = library_strategy,
    library_source     = library_source,
    library_selection  = library_selection,
    library_layout     = "paired",
    platform           = platform,
    instrument_model   = instrument_model,
    design_description = rep_len(design_description, n),
    filetype           = "fastq",
    filename           = report$filename,
    filename2          = report$filename2,
    stringsAsFactors   = FALSE
  )

  result <- list(biosample = biosample, sra = sra)

  # ---- Write outputs ---------------------------------------------------------
  if (!is.null(output_dir)) {
    dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
    stem <- file.path(output_dir, template_name)
    bs_tsv  <- paste0(stem, "_biosample_attributes.tsv")
    sra_tsv <- paste0(stem, "_sra_metadata.tsv")
    xlsx    <- paste0(stem, "_submission.xlsx")
    utils::write.table(biosample, bs_tsv, sep = "\t", quote = FALSE,
                       row.names = FALSE, na = "")
    utils::write.table(sra, sra_tsv, sep = "\t", quote = FALSE,
                       row.names = FALSE, na = "")
    writexl::write_xlsx(list(BioSample = biosample, SRA_data = sra), xlsx)
    message("Wrote ", n, " samples (", 2 * n, " FASTQ files) for package '",
            package, "':\n  ", bs_tsv, "\n  ", sra_tsv, "\n  ", xlsx)
    return(invisible(result))
  }
  result
}
