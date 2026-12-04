*********************************************************************
* MODULE   : OJSSTOP                                                 
* PROJECT  : OpenJES Scheduler (OJS) - V1.1 ASSEMBLER PREVIEW        
* FUNCTION : Companion STOP utility for OJSRES - closes the          
*            "Known operational gap" flagged in the original V1.1    
*            preview (there was no clean way to shut OJSRES down;    
*            cancelling it directly skips its own cleanup path).      
*                                                                     
*            Run as a simple batch utility (see OJSSTOP.jcl). Locates *
*            the CSA anchor, sets OJSASTOP, and POSTs OJSAECB so      
*            OJSRES wakes up, sees the stop request (it already       
*            checks OJSASTOP first thing after every wake - see       
*            OJSRES.asm), and terminates cleanly on its own.          
*                                                                     
*            SAFETY DESIGN, same philosophy as OJSJTE: if the anchor  
*            can't be found - OJSRES was never started, or CSA was    
*            cleared by an IPL since - this utility says so via WTO   
*            and exits normally. It never fails, hangs, or assumes    
*            OJSRES must be running.                                   
*                                                                     
*            This module runs as an ordinary batch job in its own     
*            address space, not inside anyone else's - it does not     
*            carry OJSJTE's "runs inside a terminating job" risk       
*            category. The CVT/CSA-discovery caveat from OJSMAC       
*            still applies equally here, though (see that macro's     
*            header comment).                                          
*********************************************************************
OJSSTOP  CSECT                                                        
         OJSPROLG R12,OJSSSAVE                                        
*                                                                       
         OJSFANCH R2,R3            R2 = ANCHOR ADDR, OR ZERO            
         LTR   R2,R2                                                    
         BNZ   OJSS020                                                  
         WTO   'OJSSTOP - ANCHOR NOT FOUND - OJSRES IS NOT ACTIVE'      
         B     OJSSEXIT                                                 
*                                                                        
OJSS020  DS    0H                                                       
         USING OJSANCH,R2                                               
         MVI   OJSASTOP+3,1        SET STOP FLAG (LOW-ORDER BYTE OF     
*                                  THE FULLWORD FLAG - SEE OJSANCH)      
         POST  OJSAECB             WAKE OJSRES                          
         WTO   'OJSSTOP - STOP REQUEST POSTED TO OJSRES'                
*                                                                         
OJSSEXIT DS    0H                                                        
         OJSEPILG 0                                                      
*                                                                          
OJSSSAVE DS    18F                 THIS MODULE'S OWN SAVE AREA           
*                                                                           
         COPY  OJSANCH                                                   
*                                                                            
*-- REAL SYSTEM CVT DSECT - STANDARD, EXPECTED MACRO CALL, NEEDED BY     *
*-- OJSFANCH FOR CVTPTR/CVTSHRVM (SEE OJSMAC's OWN HEADER COMMENT)        *
         CVT   DSECT=YES,LIST=NO                                          
*                                                                            
         LTORG                                                             
         END   OJSSTOP                                                     
