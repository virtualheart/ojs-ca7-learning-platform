/* REXX */
/*********************************************************************/
/* MODULE   : OJSLIB */
/* PROJECT  : OpenJES Scheduler (OJS) */
/* FUNCTION : Reset and allocate the OJS/ISPF libraries in the */
/*            CURRENT TSO session, so OJS starts without a */
/*            "library not allocated" / member-not-found error. */
/* */
/*            Run at the TSO READY prompt, BEFORE ISPF: */
/*              EX 'OJS.EXEC(OJSLIB)' */
/*            (or just type  OJSLIB  when SYSEXEC is set). */
/* */
/*            Do not run this from ISPF option 6 while ISPF is */
/*            active - it frees ISPPLIB/ISPMLIB underneath ISPF. */
/*********************************************************************/
ADDRESS TSO

FREEIT:
  "FREE F(SYSEXEC)"
  "FREE F(ISPPLIB)"
  "FREE F(ISPMLIB)"
  "FREE F(ISPSLIB)"
  "FREE F(ISPTLIB)"

  "ALLOC FI(SYSEXEC) DA('OJS.EXEC' 'ISP.SISPEXEC',",
        "'EUV.SEUVEXEC' 'SYS1.SBPXEXEC' 'CSQ520.SCSQEXEC',",
        "'IOE.SIOEEXEC' 'ASU.SASUEXEC') SHR REUSE"
  "ALLOC FI(ISPPLIB) DA('OJS.PANELS' 'USER.ISPPLIB',",
        "'ISP.SISPPENU') SHR REUSE"
  "ALLOC FI(ISPMLIB) DA('OJS.MSGS' 'ISP.SISPMENU') SHR REUSE"
  "ALLOC FI(ISPSLIB) DA('ISP.SISPSENU') SHR REUSE"
  "ALLOC FI(ISPTLIB) DA('ISP.SISPTENU') SHR REUSE"

  SAY 'OJSLIB: OJS/ISPF LIBRARIES ALLOCATED'
  SAY 'OJSLIB: SYSEXEC=OJS.EXEC ISPPLIB=OJS.PANELS USER.ISPPLIB'
  SAY 'OJSLIB: NOW TYPE  ISPF  AND USE OPTION O OR M'
EXIT 0
