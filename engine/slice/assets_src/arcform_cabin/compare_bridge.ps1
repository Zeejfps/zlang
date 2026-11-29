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
 $small=New-Object Drawing.Bitmap(1200,([int]($bmp.Height*1200/$bmp.Width)));$sg=[Drawing.Graphics]::FromImage($small)
 $sg.DrawImage($bmp,0,0,1200,$small.Height);$small.Save((Join-Path $out ($name+'_review.png')),[Drawing.Imaging.ImageFormat]::Png)
 $sg.Dispose();$small.Dispose()
}
$views=@('_fireplace_front','_firebox','_chimney','_chimney_close','_sil_fireplace_front','_sil_chimney_three_quarter')
$labels=@('Fireplace straight-on','Firebox close-up','Chimney 3/4','Chimney close-up','Fireplace silhouette','Chimney silhouette')
$bmp=New-Object Drawing.Bitmap(2700,1880);$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(27,29,32))
for($row=0;$row -lt 2;$row++){
 $crop=if($row -eq 0){$null}else{New-Object Drawing.Rectangle(350,120,520,700)}
 Panel $g (Join-Path $out 'refs/06_exterior_peavy_fieldstone_chimney.jpg') 0 ($row*940+40) $crop
 $g.DrawString('Peavy 06 | packed stone and mortar', $font,[Drawing.Brushes]::WhiteSmoke,16,($row*940+5))
 for($col=0;$col -lt 2;$col++){
  $i=$row*2+$col;$x=900*($col+1)
  Panel $g (Join-Path $out ($Stem+$views[$i]+'.png')) $x ($row*940+40) $null
  $g.DrawString($labels[$i],$font,[Drawing.Brushes]::WhiteSmoke,($x+16),($row*940+5))
 }
}
$name=if($Stem -eq 'cabin'){'ref_compare'}else{$Stem+'_ref_compare'}
Save-Sheet $bmp $name;$g.Dispose();$bmp.Dispose()
$bmp=New-Object Drawing.Bitmap(1800,1880);$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(27,29,32))
for($row=0;$row -lt 2;$row++){
 $i=$row+4
 Panel $g (Join-Path $out ('before_bridge/cabin'+$views[$i]+'.png')) 0 ($row*940+40) $null
 Panel $g (Join-Path $out ($Stem+$views[$i]+'.png')) 900 ($row*940+40) $null
 $g.DrawString('Approved outline',$font,[Drawing.Brushes]::WhiteSmoke,16,($row*940+5))
 $g.DrawString($labels[$i],$font,[Drawing.Brushes]::WhiteSmoke,916,($row*940+5))
}
Save-Sheet $bmp ($Stem+'_outline_compare');$g.Dispose();$bmp.Dispose()
if($Stem -eq 'cabin'){
 $bmp=New-Object Drawing.Bitmap(1800,5640);$g=[Drawing.Graphics]::FromImage($bmp);$g.Clear([Drawing.Color]::FromArgb(27,29,32))
 for($i=0;$i -lt 6;$i++){
  Panel $g (Join-Path $out ('before_bridge/cabin'+$views[$i]+'.png')) 0 ($i*940+40) $null
  Panel $g (Join-Path $out ('cabin'+$views[$i]+'.png')) 900 ($i*940+40) $null
  $g.DrawString(('Before | '+$labels[$i]),$font,[Drawing.Brushes]::WhiteSmoke,16,($i*940+5))
  $g.DrawString(('After | '+$labels[$i]),$font,[Drawing.Brushes]::WhiteSmoke,916,($i*940+5))
 }
 Save-Sheet $bmp 'compare_bridge';$g.Dispose();$bmp.Dispose()
}
$font.Dispose()
