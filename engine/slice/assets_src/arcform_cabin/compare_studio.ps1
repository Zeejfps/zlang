param([string]$Stem='cabin')
Add-Type -AssemblyName System.Drawing
$out=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../out/assets/arcform_cabin'))
$font=New-Object Drawing.Font('Segoe UI',22,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
function Panel($g,$path,$x,$y,$crop) {
 $im=[Drawing.Image]::FromFile($path)
 if($null -eq $crop){$crop=New-Object Drawing.Rectangle(0,0,$im.Width,$im.Height)}
 $r=[Math]::Min(900.0/$crop.Width,900.0/$crop.Height);$w=[int]($crop.Width*$r);$h=[int]($crop.Height*$r)
 $dst=New-Object Drawing.Rectangle(($x+(900-$w)/2),($y+(900-$h)/2),$w,$h)
 $g.DrawImage($im,$dst,$crop,[Drawing.GraphicsUnit]::Pixel);$im.Dispose()
}
function Save-Sheet($bmp,$name) {
 $bmp.Save((Join-Path $out ($name+'.png')),[Drawing.Imaging.ImageFormat]::Png)
 $small=New-Object Drawing.Bitmap(900,([int]($bmp.Height/2)));$sg=[Drawing.Graphics]::FromImage($small)
 $sg.DrawImage($bmp,0,0,900,$small.Height);$small.Save((Join-Path $out ($name+'_review.png')),[Drawing.Imaging.ImageFormat]::Png)
 $sg.Dispose();$small.Dispose()
}
$views=@('_fireplace','_firebox','_chimney','')
$refs=@('02_interior_cypress_cabin_detail.jpg','10_interior_outlook_cabin_jasper.jpg','06_exterior_peavy_fieldstone_chimney.jpg','09_exterior_carter_shields_cabin.jpg')
$crops=@((New-Object Drawing.Rectangle(260,270,800,1300)),(New-Object Drawing.Rectangle(650,570,630,620)),(New-Object Drawing.Rectangle(350,120,520,700)),$null)
$labels=@('Cypress: broad taper and heavy opening','Jasper: full-width raised hearth','Peavy: stack and broken silhouette','Carter Shields: cabin context')
$bmp=New-Object Drawing.Bitmap(1800,3760);$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(27,29,32))
for($i=0;$i -lt 4;$i++){
 Panel $g (Join-Path $out ('refs/'+$refs[$i])) 0 ($i*940+40) $crops[$i]
 Panel $g (Join-Path $out ($Stem+$views[$i]+'.png')) 900 ($i*940+40) $null
 $g.DrawString($labels[$i],$font,[Drawing.Brushes]::WhiteSmoke,16,($i*940+5))
 $g.DrawString(('Textured studio | '+$Stem),$font,[Drawing.Brushes]::WhiteSmoke,916,($i*940+5))
}
$name=if($Stem -eq 'cabin'){'ref_compare'}else{$Stem+'_ref_compare'}
Save-Sheet $bmp $name;$g.Dispose();$bmp.Dispose()
if($Stem -eq 'cabin'){
 $bmp=New-Object Drawing.Bitmap(1800,3760);$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(27,29,32))
 for($i=0;$i -lt 4;$i++){
  Panel $g (Join-Path $out ('before_studio/textured'+$views[$i]+'.png')) 0 ($i*940+40) $null
  Panel $g (Join-Path $out ('cabin'+$views[$i]+'.png')) 900 ($i*940+40) $null
  $g.DrawString('Packed stone | textured',$font,[Drawing.Brushes]::WhiteSmoke,16,($i*940+5))
  $g.DrawString('Studio masses | textured',$font,[Drawing.Brushes]::WhiteSmoke,916,($i*940+5))
 }
 Save-Sheet $bmp 'compare_studio';$g.Dispose();$bmp.Dispose()
}
$font.Dispose()
